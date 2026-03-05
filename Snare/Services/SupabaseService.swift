import Foundation
import SwiftUI
import Supabase
import Realtime


@MainActor
class SupabaseService: ObservableObject {
    static let shared = SupabaseService()

    // Use environment configuration instead of hardcoded values
    let supabaseUrl = AppConfig.shared.supabaseUrl
    let supabaseKey = AppConfig.shared.supabaseAnonKey
    private let spotifyClientId = AppConfig.shared.spotifyClientId
    private let appleTeamId = AppConfig.shared.appleTeamId

    let client: SupabaseClient
    var messageChannels: [String: RealtimeChannel] = [:]
    var allMessagesChannel: RealtimeChannel?
    lazy var authService = AuthService.shared
    private lazy var musicService = MusicService.shared

    // Cache for song ratings (optional lightweight session cache)
    private var songRatingCache: [String: SongRating] = [:]

    public var useMockData: Bool = false

    // Simple in-memory cache so we don't repeatedly hit Supabase for song records we already fetched this session.
    var songCache: [String: Song] = [:]
    let songFetchChunkSize = 10

    private init() {
        let supabaseUrlString = AppConfig.shared.supabaseUrl
        let supabaseAnonKey = AppConfig.shared.supabaseAnonKey



        guard let supabaseUrl = URL(string: supabaseUrlString), AppConfig.shared.isConfigurationValid else {
            assertionFailure("Supabase configuration missing or invalid: \(AppConfig.shared.configurationError ?? supabaseUrlString)")
            // Provide a non-functional fallback so the app doesn't crash in production
            self.client = SupabaseClient(
                supabaseURL: URL(string: "https://invalid.supabase.co")!,
                supabaseKey: "invalid"
            )
            return
        }

        // Configure a custom URLSession with a 15-second timeout
        let sessionConfiguration = URLSessionConfiguration.default
        sessionConfiguration.timeoutIntervalForRequest = 60.0
        let customSession = URLSession(configuration: sessionConfiguration)


        self.client = SupabaseClient(
            supabaseURL: supabaseUrl,
            supabaseKey: supabaseAnonKey,
            options: .init(
                global: .init(
                    session: customSession
                )
            )
        )

    }

    // MARK: - Realtime Auth Binding
    func configureRealtimeAuthForCurrentSession() {
        if let accessToken = authService.session?.accessToken {
            // Ensure Realtime uses the user JWT for the next connect/subscribe
            print("[SupabaseService][Realtime] setAuth token prefix=\(accessToken.prefix(8))")
            client.realtime.setAuth(accessToken)
        } else {
            // No user session → drop realtime connections so we don't keep anon sockets around
            print("[SupabaseService][Realtime] no session; disconnecting realtime")
            client.realtime.disconnect()
            // Clear any cached channels
            messageChannels.removeAll()
            allMessagesChannel = nil
        }
    }

    // MARK: - Profile

    func fetchUserProfileAsync(userId: String) async throws -> Profile {
        let response: [Profile] = try await client
            .from("profiles")
            .select()
            .eq("id", value: userId)
            .execute()
            .value

        guard let profile = response.first else {
            throw NSError(domain: "SupabaseService", code: 404, userInfo: [NSLocalizedDescriptionKey: "User not found"])
        }

        return profile
    }

    // MARK: - Friends Listening Activity (Legacy)

    func fetchFriendsListeningActivityAsync() async throws -> [ListeningHistory] {
        // Try to get the current user session properly
        do {
            let session = try await client.auth.session
            let userId = session.user.id

            // For now, return an empty array since this is a mock endpoint
            // In a real implementation, this would query the database for friends' activity
            return []

            // Commented out the original implementation that was causing the crash:
            /*
            let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_friends_listening")!
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.addValue("application/json", forHTTPHeaderField: "Content-Type")
            request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
            request.addValue(supabaseKey, forHTTPHeaderField: "apikey")

            let body: [String: Any] = ["user_id": userId.uuidString]
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)

            let (data, _) = try await URLSession.shared.data(for: request)
            return try JSONDecoder().decode([ListeningHistory].self, from: data)
            */
        } catch {
            // If user is not authenticated, return empty array instead of crashing

            return []
        }
    }

    enum SupabaseServiceError: Error {
        case profileNotFound
    }



    // MARK: - Platform Connections (moved to extension)


    // MARK: - Listening History Operations

    func saveListeningHistory<T: Codable>(_ history: T) async throws {
        try await client.database
            .from("listening_history")
            .insert(history)
            .execute()

        // ULTRA-FAST: Clear listening history cache when new data is added
        listeningHistoryCache.removeAll()
    }

    /// Clear the listening history cache for a specific user or all users
    func clearListeningHistoryCache(for userId: UUID? = nil) {
        if let userId = userId {
            // Clear cache for specific user
            let keysToRemove = listeningHistoryCache.keys.filter { $0.hasPrefix(userId.uuidString) }
            for key in keysToRemove {
                listeningHistoryCache.removeValue(forKey: key)
            }
        } else {
            // Clear all cache
            listeningHistoryCache.removeAll()
        }
    }

    // ULTRA-FAST: Simple cache for listening history to avoid repeated API calls
    fileprivate var listeningHistoryCache: [String: (data: [ListeningHistory], timestamp: Date)] = [:]
    fileprivate let listeningHistoryCacheDuration: TimeInterval = 300 // 5 minutes

    /// Check if listening history is cached for a given key
    func hasListeningHistoryCache(for cacheKey: String) async -> Bool {
        if let cached = listeningHistoryCache[cacheKey],
           Date().timeIntervalSince(cached.timestamp) < listeningHistoryCacheDuration {
            return true
        }
        return false
    }


    func fetchListeningHistory(userId: UUID, limit: Int = 50, offset: Int = 0) async throws -> [ListeningHistory] {
        // ULTRA-FAST: Check cache first for instant response
        let cacheKey = "\(userId.uuidString)_\(limit)_\(offset)"
        if let cached = listeningHistoryCache[cacheKey],
           Date().timeIntervalSince(cached.timestamp) < listeningHistoryCacheDuration {
            return cached.data
        }

        let response: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, song:songs(*), user:profiles!user_id(*), music_platforms(*)")
            .eq("user_id", value: userId.uuidString)
            .order("timestamp", ascending: false)
            .limit(limit)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value

        // Filter out blocked songs
        let filteredResponse = await filterBlockedSongs(response, for: userId)

        // Normalize artwork URLs for songs to fix musicKit:// URL issues
        let normalizedResponse = normalizeListeningHistoryArtworkUrls(filteredResponse)

        // ULTRA-FAST: Cache the result for future requests
        listeningHistoryCache[cacheKey] = (data: normalizedResponse, timestamp: Date())

        return normalizedResponse
    }

    // PERFORMANCE: Batched check for users who have any listening history
    /// Returns a Set of user_id strings (lowercased) for users who have at least one listening_history row.
    /// Optimized to perform a single IN query instead of N sequential lookups.
    func getUsersWhoHaveTracked(userIds: [UUID]) async throws -> Set<String> {
        guard !userIds.isEmpty else { return [] }
        #if DEBUG
        let __perf_start = CFAbsoluteTimeGetCurrent()
        #endif
        // Use server-side DISTINCT via RPC to avoid row-cap bias and heavy-listener skew.
        // Chunk requests to stay under payload limits for very large following lists.
        struct RPCParams: Encodable { let p_user_ids: [String] }
        var distinctUserIdsLower: Set<String> = []
        let chunkSize = 200
        var idx = 0
        while idx < userIds.count {
            let end = min(idx + chunkSize, userIds.count)
            let chunk = Array(userIds[idx..<end]).map { $0.uuidString }
            let rows: [String] = try await client.database
                .rpc("get_users_who_have_tracked", params: RPCParams(p_user_ids: chunk))
                .execute()
                .value
            for id in rows { distinctUserIdsLower.insert(id.lowercased()) }
            idx = end
        }
        #if DEBUG
        let __perf_ms = (CFAbsoluteTimeGetCurrent() - __perf_start) * 1000
        print(String(format: "PERF Supabase.batched_hasEverTracked: %.1f ms (in=%d, out=%d)", __perf_ms, userIds.count, distinctUserIdsLower.count))
        #endif
        return distinctUserIdsLower
    }

    func getListeningHistoryCount(userId: UUID) async throws -> Int {
        let response = try await client.database
            .from("listening_history")
            .select("id", count: .exact)
            .eq("user_id", value: userId.uuidString)
            .execute()
        return response.count ?? 0
    }

    func deleteListeningHistoryEntry(entryId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        try await client.database
            .from("listening_history")
            .delete()
            .eq("id", value: entryId.uuidString)
            .eq("user_id", value: userId.uuidString) // Ensure user can only delete their own entries
            .execute()
    }

    // Compatibility shim to preserve previous API while routing to ListeningHistoryService.
    // Returns the most recent aggregated listening history across the provided users, limited to `limit`.
    func fetchBulkMostRecentListeningHistory(userIds: [UUID], limit: Int = 50) async throws -> [ListeningHistory] {
        guard !userIds.isEmpty else { return [] }
        // Delegate to optimized service which fairly distributes per-user results.
        let combined = try await ListeningHistoryService.shared.getRecentActivityForUsers(userIds: userIds)
        if limit > 0 && combined.count > limit {
            return Array(combined.prefix(limit))
        }
        return combined
    }

    /// Normalizes artwork URLs for songs in listening history loaded from database
    private func normalizeListeningHistoryArtworkUrls(_ histories: [ListeningHistory]) -> [ListeningHistory] {
        return histories.map { history in
            guard var song = history.song else { return history }

            // Apply artwork URL normalization
            if song.albumArtUrl.hasPrefix("musicKit://") {

                // User-specific URLs won't work cross-user, return empty to trigger fallback in UI
                song = Song(
                    id: song.id,
                    title: song.title,
                    artist: song.artist,
                    album: song.album,
                    albumArtUrl: "", // Empty URL will trigger fallback in MusicArtworkView
                    duration: song.duration,
                    genre: song.genre,
                    releaseDate: song.releaseDate,
                    createdAt: song.createdAt,
                    spotifyId: song.spotifyId,
                    appleMusicId: song.appleMusicId,
                    previewUrl: song.previewUrl,
                    externalUrls: song.externalUrls,
                    playedAt: song.playedAt,
                    isrc: song.isrc
                )
            }

            // Create new ListeningHistory with normalized song
            return ListeningHistory(
                id: history.id,
                userId: history.userId,
                songId: history.songId,
                platformId: history.platformId,
                timestamp: history.timestamp,
                durationSeconds: history.durationSeconds,
                importedAt: history.importedAt,
                source: history.source,
                externalReference: history.externalReference,
                shareType: history.shareType,
                shareMessage: history.shareMessage,
                isPromoted: history.isPromoted,
                user: history.user,
                song: song,
                platform: history.platform
            )
        }
    }

    // MARK: - Platform Connections

    func fetchPlatformConnections() async throws -> [PlatformConnection] {
        let userIdString = try await client.auth.session.user.id
        let query = client.database
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: userIdString)
            .eq("is_active", value: true)
        return try await query.execute().value
    }

    func connectToMusicPlatformAsync(platformID: String, authCode: String) async throws -> PlatformConnection {
        guard let session = AuthService.shared.session else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }

        struct ConnectParams: Encodable {
            let platform_id: String
            let auth_code: String
            let user_id: String
        }

        let params = ConnectParams(
            platform_id: platformID,
            auth_code: authCode,
            user_id: session.user.id.uuidString
        )

        return try await client.functions
            .invoke("connect_music_platform", options: .init(body: params))
    }
}
