import Foundation
import Combine
import MusicKit
import Supabase

@MainActor
final class ListeningHistoryService: ObservableObject {
    static let shared = ListeningHistoryService()
    
    // Add sync lock to prevent concurrent syncs
    private var isSyncInProgress = false
    private let syncLock = NSLock()
    
    private let client: SupabaseClient?
    @Published var initializationError: String?
    
    private let supabaseService = SupabaseService.shared
    private let profileService = ProfileService.shared
    private let musicService = MusicService.shared
    private let appleMusicService = AppleMusicService.shared
    private let spotifyService = SpotifyService.shared
    private let dateFormatter = ISO8601DateFormatter()
    
    // Cache for platform IDs looked up from the database at runtime. Keyed by the
    // value in `music_platforms.api_identifier` (e.g. "spotify", "apple_music").
    private var platformIdCache: [String: String] = [:]
    
            // Replace these with actual UUIDs from the music_platforms table
    private let appleMusicPlatformId = "245d86e8-4d9a-4e6b-8c6c-551b3830f4af"
    private let spotifyPlatformId = "b715612c-4085-45a6-9894-83c77448d6e5"
    
    // MARK: - Sync Stats Tracking
    private let totalSongsKey = "totalSongsSynced"
    
    /// Total number of songs successfully synced and stored for the current user.
    @Published private(set) var totalSongsSynced: Int = 0
    
    /// Timestamp of the most recent successful sync (any platform).
    @Published private(set) var lastSyncDate: Date? = nil
    
    private init() {
        // Check if configuration is valid
        guard AppConfig.shared.isConfigurationValid else {
            self.client = nil
            self.initializationError = AppConfig.shared.configurationError
            return
        }
        
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            self.client = nil
            self.initializationError = "Invalid Supabase URL in configuration"
            return
        }
        
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
        self.initializationError = nil
        
        dateFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        
        // Load persisted sync stats
        totalSongsSynced = UserDefaults.standard.integer(forKey: totalSongsKey)
        
        if let timestamp = UserDefaults.standard.object(forKey: lastSyncKey) as? Double {
            lastSyncDate = Date(timeIntervalSince1970: timestamp)
        }
    }
    
    // Sync both Spotify and Apple Music history with concurrency protection
    func syncAllPlatforms() async {
        guard let client = client else {
            return
        }
        
        // Don't sync if user is not authenticated
        guard AuthService.shared.session != nil else { 
            return 
        }
        
        // Check if sync is already in progress
        syncLock.lock()
        if isSyncInProgress {
            syncLock.unlock()
            return
        }
        isSyncInProgress = true
        syncLock.unlock()
        
        defer {
            syncLock.lock()
            isSyncInProgress = false
            syncLock.unlock()
        }
        
        let enableHistory: Bool = {
            if UserDefaults.standard.object(forKey: "enableListeningHistory") == nil {
                // Default to true if the key has never been set
                return true
            }
            return UserDefaults.standard.bool(forKey: "enableListeningHistory")
        }()

        // PHASE 1 OPTIMIZATION: Use parallel sync for better performance
        await withTaskGroup(of: Int.self) { group in
            group.addTask {
                return await self.syncAppleMusicHistory()
            }
            
            group.addTask {
                return await self.syncSpotifyHistory()
            }
            
            var totalNewSongs = 0
            for await count in group {
                totalNewSongs += count
            }
            
        }
    }
    
    /// Sync exactly 30 tracks from each platform for onboarding completion
    func syncOnboardingTracks() async {
        guard let client = client else {
            return
        }
        
        // Get the user's actual platform connections
        let connections = try? await SupabaseService.shared.fetchUserPlatformConnectionsAsync()
        let connectedPlatforms = connections ?? []
        
        
        // Only sync platforms that are actually connected
        var totalNewSongs = 0
        
        for connection in connectedPlatforms {
            if connection.isActive {
                let platformName = connection.platform?.name ?? "Unknown"
                let platformId = connection.platformId.uuidString
                
                
                if platformId == "b715612c-4085-45a6-9894-83c77448d6e5" { // Spotify
                    // Check if user has full access (not waitlisted)
                    if connection.status == "waitlisted" {
                    } else {
                        let spotifyCount = await performSpotifySyncOnboarding()
                        totalNewSongs += spotifyCount
                    }
                } else if platformId == "245d86e8-4d9a-4e6b-8c6c-551b3830f4af" { // Apple Music
                    let appleMusicCount = await performAppleMusicSyncOnboarding()
                    totalNewSongs += appleMusicCount
                }
            }
        }
        
        
        // Post notification if any new plays were synced
        if totalNewSongs > 0 {
            NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
        }
        
        // Persist stats
        updateSyncStats(newPlaysCount: totalNewSongs)
    }
    
    /// Sync exactly 30 tracks from a specific platform for onboarding completion
    func syncOnboardingTracksForPlatform(_ platformName: String) async {
        guard let client = client else {
            return
        }
        
        
        var newSongsCount = 0
        
        switch platformName.lowercased() {
        case "spotify":
            newSongsCount = await performSpotifySyncOnboarding()
        case "apple music":
            newSongsCount = await performAppleMusicSyncOnboarding()
        default:
            return
        }
        
        
        // Post notification if any new plays were synced
        if newSongsCount > 0 {
            NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
        }
        
        // Persist stats
        updateSyncStats(newPlaysCount: newSongsCount)
    }
    
    func fetchCombinedActivityFeed() async throws -> [ListeningHistory] {
        guard let client = client else {
            throw NSError(domain: "ListeningHistoryService", code: 1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        // Fetch friends' activity
        let friendsHistory = try await supabaseService.fetchFriendsListeningActivityAsync()
        
        // Fetch current user's activity
        var currentUserHistory: [ListeningHistory] = []
        if let currentUserID = try? await ProfileService.shared.getCurrentUserId() {
            // Check if listening history is enabled
            let enableHistory: Bool = {
                if UserDefaults.standard.object(forKey: "enableListeningHistory") == nil {
                    return true
                }
                return UserDefaults.standard.bool(forKey: "enableListeningHistory")
            }()
            
            // Only fetch current user's history if it's enabled
            if enableHistory {
                currentUserHistory = try await supabaseService.fetchListeningHistory(userId: currentUserID, limit: 20)
            }
        }
        
        // Combine and sort by timestamp
        let combinedActivities = (friendsHistory + currentUserHistory)
            .sorted { $0.timestamp > $1.timestamp }
        
        // Remove duplicates, keeping the first occurrence
        var uniqueActivities: [ListeningHistory] = []
        var seenIDs = Set<UUID>()
        for activity in combinedActivities {
            if !seenIDs.contains(activity.id) {
                uniqueActivities.append(activity)
                seenIDs.insert(activity.id)
            }
        }
        
        return uniqueActivities
    }
    
    // MARK: - Platform-Specific Sync
    
    // PHASE 1 OPTIMIZATION: Add limited sync methods for quick sync operations
    func syncAppleMusicHistory(limit: Int? = nil) async -> Int {
        return await syncAppleMusicHistoryInternal(limit: limit)
    }
    
    func syncSpotifyHistory(limit: Int? = nil) async -> Int {
        return await syncSpotifyHistoryInternal(limit: limit)
    }
    
    // PHASE 1 OPTIMIZATION: Internal sync methods with limit support
    private func syncAppleMusicHistoryInternal(limit: Int? = nil) async -> Int {
        guard let client = client else {
            return 0
        }
        
        let enableHistory: Bool = {
            if UserDefaults.standard.object(forKey: "enableListeningHistory") == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: "enableListeningHistory")
        }()
        if !enableHistory {
            return 0
        }
        
        let result = await performAppleMusicSync(limit: limit)
        
        // Post notification if any new plays were synced
        if result > 0 {
            NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
        }
        
        // Persist stats
        updateSyncStats(newPlaysCount: result)
        
        return result
    }
    
    private func syncSpotifyHistoryInternal(limit: Int? = nil) async -> Int {
        guard let client = client else {
            return 0
        }
        
        let enableHistory: Bool = {
            if UserDefaults.standard.object(forKey: "enableListeningHistory") == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: "enableListeningHistory")
        }()
        if !enableHistory {
            return 0
        }
        
        let result = await performSpotifySync(limit: limit)
        
        // Post notification if any new plays were synced
        if result > 0 {
            NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
        }
        
        // Persist stats
        updateSyncStats(newPlaysCount: result)
        
        return result
    }
    
    // MARK: - Song Playback
    
    func fetchLastListenedSong(for userId: String) async -> Song? {
        guard let client = client else {
            return nil
        }
        
        do {
            // First, check if the user has listening activity privacy enabled
            let userProfile: Profile? = try await supabaseService.fetchUserProfileAsync(userId: userId)
            
            // Check privacy settings - if show_listening_activity is false, don't show any history
            if let privacySettings = userProfile?.privacy_settings,
               !(privacySettings.show_listening_activity ?? true) {
                return nil
            }
            
            let history: [ListeningHistory] = try await supabaseService.fetchListeningHistory(userId: UUID(uuidString: userId)!, limit: 1)
            guard let lastListen = history.first, var song = lastListen.song else {
                return nil
            }
            
            // Create a new song instance with the correct playedAt timestamp
            let songWithTimestamp = Song(
                id: song.id,
                title: song.title,
                artist: song.artist,
                album: song.album,
                albumArtUrl: song.albumArtUrl,
                duration: song.duration,
                genre: song.genre,
                releaseDate: song.releaseDate,
                createdAt: song.createdAt,
                spotifyId: song.spotifyId,
                appleMusicId: song.appleMusicId,
                previewUrl: song.previewUrl,
                externalUrls: song.externalUrls,
                playedAt: lastListen.timestamp, // Use the history timestamp
                isrc: song.isrc,
                about: song.about
            )
            
            return songWithTimestamp
        } catch {
            return nil
        }
    }
    
    // MARK: - Internal Sync Methods (no concurrency protection)
    
    // PHASE 1 OPTIMIZATION: Updated to support limit parameter for quick sync
    private func performAppleMusicSync(limit: Int? = nil) async -> Int {
        // First, check if we're authorized.
        var isAuthorized = await AppleMusicAuthService.shared.isAuthorized()
        if !isAuthorized {
            _ = await AppleMusicAuthService.shared.requestAuthorization()
            isAuthorized = await AppleMusicAuthService.shared.isAuthorized()
        }
   // If we're still not authorized after the check and potential request, skip the sync.
        guard isAuthorized else {
            return 0
        }
        
        do {
            print("[AM][Sync] performAppleMusicSync begin, limit=\(limit as Any)")
            let applePlays = try await syncAppleMusic(limit: limit)
            Task {
                await SupabaseService.shared.logSyncEvent(
                    platform: "apple_music",
                    status: "success",
                    tracksProcessed: applePlays
                )
            }
            print("[AM][Sync] performAppleMusicSync success, stored=\(applePlays)")
            return applePlays
        } catch {
            Task {
                await SupabaseService.shared.logSyncEvent(
                    platform: "apple_music",
                    status: "failed",
                    errorMessage: error.localizedDescription
                )
            }
            print("[AM][Sync] performAppleMusicSync error: \(error.localizedDescription)")
            return 0
        }
    }
    
    // PHASE 1 OPTIMIZATION: Updated to support limit parameter for quick sync
    private func performSpotifySync(limit: Int? = nil) async -> Int {
        guard let client = client else {
            return 0
        }
        
        do {
            if let connection = try await SpotifyAuthService.shared.getTokens() {
                // Check if user has full access (not waitlisted)
                if connection.status == "waitlisted" {
                    return 0
                }
                
                let spotifyPlays = try await syncSpotify(limit: limit)
                
                Task {
                    await SupabaseService.shared.logSyncEvent(
                        platform: "spotify",
                        status: "success",
                        tracksProcessed: spotifyPlays
                    )
                }

                return spotifyPlays
            } else {
                return 0
            }
        } catch {
            Task {
                await SupabaseService.shared.logSyncEvent(
                    platform: "spotify",
                    status: "failed",
                    errorMessage: error.localizedDescription
                )
            }
            return 0
        }
    }
    
    private func performAppleMusicSyncOnboarding() async -> Int {
        // First, check if we're authorized.
        var isAuthorized = await AppleMusicAuthService.shared.isAuthorized()
        if !isAuthorized {
            _ = await AppleMusicAuthService.shared.requestAuthorization()
            isAuthorized = await AppleMusicAuthService.shared.isAuthorized()
        }
        
        // If we're still not authorized after the check and potential request, skip the sync.
        guard isAuthorized else {
            return 0
        }
        
        do {
            let applePlays = try await syncAppleMusicOnboarding()
            return applePlays
        } catch {
            return 0
        }
    }
    
    private func performSpotifySyncOnboarding() async -> Int {
        guard let client = client else {
            return 0
        }
        
        do {
            if let _ = try await SpotifyAuthService.shared.getTokens() {
                let spotifyPlays = try await syncSpotifyOnboarding()
                return spotifyPlays
            } else {
                return 0
            }
        } catch {
            return 0
        }
    }
    
    // PHASE 1 OPTIMIZATION: Updated to support limit parameter for quick sync
    private func syncAppleMusic(limit: Int? = nil) async throws -> Int {
        var newPlaysCount = 0

        // PHASE 1 OPTIMIZATION: Use provided limit or default to 30
        let syncLimit = limit ?? 30
        let recentlyPlayed = try await AppleMusicService.shared.getRecentlyPlayed(limit: syncLimit)
        print("[AM][Sync] fetched recentlyPlayed count=\(recentlyPlayed.count) limit=\(syncLimit)")

        if recentlyPlayed.isEmpty {
            print("[AM][Sync] no recently played returned, skipping")
            return 0
        }
        
        // Process all recently played songs. The storeRecentlyPlayed function now handles
        // ----------------------------------------------------------------------
        // IMPROVED Heuristic de-duplication for Apple Music
        // ----------------------------------------------------------------------
        // Apple Music's API does NOT include a played-at timestamp, which means we
        // cannot rely solely on `storeRecentlyPlayed`'s timestamp-based checks to
        // avoid duplicates. Instead we remember the *last* track we saw in the
        // most recent successful sync. On the next sync we walk the "recently
        // played" list until we encounter that track – everything *before* that
        // is new and needs to be stored, everything after has already been
        // persisted.

        // Look-up the last Apple Music song ID we stored (if any).
        let lastSeenId = getLastSeenAppleMusicSong()?.songId
        print("[AM][Sync] lastSeenId=\(lastSeenId ?? "nil")")

        // Collect new songs until we hit the previously seen track.
        var songsToStore: [Song] = []
        var hitLastSeen = false
        
        for song in recentlyPlayed {
            // Check for cancellation before processing each song
            try Task.checkCancellation()
            
            let currentId = song.appleMusicId ?? song.id.uuidString
            
            // Check if we've hit the last seen song
            if let lastSeenId = lastSeenId, currentId == lastSeenId {
                print("[AM][Sync] hit lastSeenId=\(lastSeenId), stopping collection. queued=\(songsToStore.count)")
                hitLastSeen = true
                break
            }
            
            songsToStore.append(song)
            let ts = song.playedAt?.ISO8601Format() ?? "nil"
            print("[AM][Sync] queue to store: \(song.title) — \(song.artist) id=\(currentId) playedAt=\(ts)")
        }
        
        // If we didn't hit the last seen song, process more tracks to ensure we're not missing anything
        if !hitLastSeen && songsToStore.count < min(5, recentlyPlayed.count) {
            print("[AM][Sync] didn't hit lastSeenId, processing additional tracks to ensure coverage")
            let additionalTracks = Array(recentlyPlayed.prefix(min(10, recentlyPlayed.count)))
            songsToStore = Array(Set(songsToStore + additionalTracks)) // Remove duplicates
        }

        // Insert in chronological order (oldest first) for realistic timestamps.
        for song in songsToStore.reversed() {
            // Check for cancellation before storing each song
            try Task.checkCancellation()
            
            print("[AM][Store] attempt: \(song.title) — \(song.artist) id=\(song.appleMusicId ?? song.id.uuidString) playedAt=\(song.playedAt?.ISO8601Format() ?? "nil")")
            if await storeRecentlyPlayed(song, source: "apple_music") {
                newPlaysCount += 1
                print("[AM][Store] success: \(song.title) — \(song.artist)")
            } else {
                print("[AM][Store] skipped/failed: \(song.title) — \(song.artist)")
            }
        }

        // Remember the very first song from this fetch so we can recognise it
        // next time and avoid re-inserting duplicates.
        if let firstSong = recentlyPlayed.first {
            let newLastSeenId = firstSong.appleMusicId ?? firstSong.id.uuidString
            setLastSeenAppleMusicSongId(newLastSeenId)
            print("[AM][Sync] updated lastSeenId -> \(newLastSeenId)")
        }
        
        return newPlaysCount
    }
    
    // PHASE 1 OPTIMIZATION: Updated to support limit parameter for quick sync
    private func syncSpotify(limit: Int? = nil) async throws -> Int {
        var newPlaysCount = 0

        // PHASE 1 OPTIMIZATION: Use provided limit or default to 50
        let syncLimit = limit ?? 50
        // Fetch the timestamp of the last successfully synced Spotify track
        let lastSyncTimestamp = await getLastSpotifySyncTimestamp()

        let recentlyPlayed = try await SpotifyService.shared.getRecentlyPlayed(limit: syncLimit, after: lastSyncTimestamp)

        // Process all recently played songs. The storeRecentlyPlayed function now handles
        // robust deduplication, allowing for ISRC enrichment.
        for song in recentlyPlayed {
            if await storeRecentlyPlayed(song, source: "spotify") {
                newPlaysCount += 1
            }
        }
        
        return newPlaysCount
    }
    
    // Onboarding-specific sync methods that pull exactly 30 tracks
    private func syncAppleMusicOnboarding() async throws -> Int {
        var newPlaysCount = 0

        // Get exactly 30 recently played songs from Apple Music for onboarding
        let recentlyPlayed = try await AppleMusicService.shared.getRecentlyPlayed(limit: 30)

        if recentlyPlayed.isEmpty {
            return 0
        }

        // For onboarding, we want to store all tracks without deduplication
        // since this is the user's first sync
        for song in recentlyPlayed {
            if await storeRecentlyPlayed(song, source: "apple_music") {
                newPlaysCount += 1
            }
        }
        
        return newPlaysCount
    }
    
    private func syncSpotifyOnboarding() async throws -> Int {
        var newPlaysCount = 0

        // Get exactly 30 recently played songs from Spotify for onboarding
        let recentlyPlayed = try await SpotifyService.shared.getRecentlyPlayed(limit: 30)


        // For onboarding, we want to store all tracks without deduplication
        // since this is the user's first sync
        for song in recentlyPlayed {
            if await storeRecentlyPlayed(song, source: "spotify") {
                newPlaysCount += 1
            }
        }
        
        return newPlaysCount
    }
    
    // --- Apple Music Heuristic Deduplication ---
    private let lastSeenAppleMusicSongIDsKey = "lastSeenAppleMusicSongIDs"
    private let lastSeenAppleMusicSongKey = "lastSeenAppleMusicSong"
    
    struct LastSeenSong: Codable {
        let songId: String
    }
    
    private func getLastSeenAppleMusicSong() -> LastSeenSong? {
        if let data = UserDefaults.standard.data(forKey: lastSeenAppleMusicSongKey),
           let lastSeen = try? JSONDecoder().decode(LastSeenSong.self, from: data) {
            return lastSeen
        }
        return nil
    }
    private func setLastSeenAppleMusicSongId(_ songId: String?) {
        if let songId = songId {
            let lastSeen = LastSeenSong(songId: songId)
            if let data = try? JSONEncoder().encode(lastSeen) {
                UserDefaults.standard.set(data, forKey: lastSeenAppleMusicSongKey)
            }
        } else {
            UserDefaults.standard.removeObject(forKey: lastSeenAppleMusicSongKey)
        }
    }
    func resetAppleMusicHeuristicCache() {
        UserDefaults.standard.removeObject(forKey: "apple_music_last_seen_id")
        UserDefaults.standard.removeObject(forKey: "apple_music_last_sync_timestamp")
        setLastSeenAppleMusicSongId(nil)
    }
    

    
    // MARK: - Listening History Database Operations
    
    /// Checks if a listening history entry exists for a given user, song, and timestamp
    func listeningHistoryExists(userId: String, songId: UUID, timestamp: Date) async throws -> Bool {
        guard let client = client else {
            throw NSError(domain: "ListeningHistoryService", code: 1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let isoFormatter = ISO8601DateFormatter()
        let timestampString = isoFormatter.string(from: timestamp)
        let response = try await client.database
            .from("listening_history")
            .select()
            .eq("user_id", value: userId)
            .eq("song_id", value: songId.uuidString)
            .eq("timestamp", value: timestampString)
            .execute()
        return !((response.value as? [[String: Any]])?.isEmpty ?? true)
    }
    
    /// Checks if a listening history entry exists for a given external_reference
    func listeningHistoryExternalReferenceExists(externalReference: String) async throws -> Bool {
        guard let client = client else {
            throw NSError(domain: "ListeningHistoryService", code: 1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let response = try await client.database
            .from("listening_history")
            .select()
            .eq("external_reference", value: externalReference)
            .execute()
        return !((response.value as? [[String: Any]])?.isEmpty ?? true)
    }
    
    /// Get recent plays of a song within a time window
    /// - Parameters:
    ///   - songId: The ID of the song to check
    ///   - userId: The ID of the user
    ///   - withinSeconds: The time window in seconds to check for recent plays
    /// - Returns: Array of listening history entries
    func getRecentPlaysForSong(songId: String, userId: String, withinSeconds: Int) async throws -> [ListeningHistory] {
        guard let client = client else {
            throw NSError(domain: "ListeningHistoryService", code: 1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let now = Date()
        let cutoffTime = now.addingTimeInterval(-Double(withinSeconds))
        
        let response = try await client.database
            .from("listening_history")
            .select()
            .eq("song_id", value: songId)
            .eq("user_id", value: userId)
            .gte("timestamp", value: cutoffTime)
            .execute()
        
        // Safely handle the response data
        guard let responseData = response.value as? [[String: Any]] else {
            return []
        }
        
        // Convert the response data to JSON data
        let jsonData = try JSONSerialization.data(withJSONObject: responseData)
        
        // Decode the JSON data into ListeningHistory objects
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([ListeningHistory].self, from: jsonData)
    }

    /// Get recent listening history from all platforms
    /// - Parameter limit: Maximum number of items to return
    /// - Returns: Array of recently played songs
    func getRecentHistory(limit: Int = 50) async throws -> [Song] {
        guard let client = client else {
            throw NSError(domain: "ListeningHistoryService", code: 1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        return try await musicService.getRecentSongs(limit: limit)
    }
    
    /// Get listening history for a specific date range
    /// - Parameters:
    ///   - startDate: Start date of the range
    ///   - endDate: End date of the range
    /// - Returns: Array of songs played in the date range
    func getHistoryForDateRange(startDate: Date, endDate: Date) async throws -> [Song] {
        guard let client = client else {
            throw NSError(domain: "ListeningHistoryService", code: 1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        return try await musicService.getSongsInDateRange(startDate: startDate, endDate: endDate)
    }
    
    /// Get listening history for a specific artist
    /// - Parameter artist: Name of the artist
    /// - Returns: Array of songs by the artist
    func getHistoryForArtist(_ artist: String) async throws -> [Song] {
        guard let client = client else {
            throw NSError(domain: "ListeningHistoryService", code: 1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        return try await musicService.getSongsByArtist(artist)
    }
    
    /// Get listening history for a specific album
    /// - Parameter album: Name of the album
    /// - Returns: Array of songs from the album
    func getHistoryForAlbum(_ album: String) async throws -> [Song] {
        guard let client = client else {
            throw NSError(domain: "ListeningHistoryService", code: 1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        return try await musicService.getSongsByAlbum(album)
    }

    /// Fetches the timestamp of the most recent Spotify play for the current user.
    /// - Returns: The most recent `Date`, or `nil` if no history is found.
    func getLastSpotifySyncTimestamp() async -> Date? {
        guard let client = client, let userId = try? await profileService.getCurrentUserId() else {
            return nil
        }
        
        do {
            let response: [ListeningHistory] = try await client.database
                .from("listening_history")
                .select("*")
                .eq("user_id", value: userId.uuidString)
                .eq("platform_id", value: spotifyPlatformId) // Assuming spotifyPlatformId is available
                .order("timestamp", ascending: false)
                .limit(1)
                .execute()
                .value
            
            return response.first?.timestamp
        } catch {
            return nil
        }
    }
    
    func getRecentActivityForUsers(userIds: [UUID]) async throws -> [ListeningHistory] {
        guard let client = client else {
            throw NSError(domain: "ListeningHistoryService", code: 1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        if userIds.isEmpty {
            return []
        }
        
        let uuidStrings = userIds.map { $0.uuidString }
        
        let response: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, song:songs(*), user:profiles(*)")
            .in("user_id", value: uuidStrings)
            .order("timestamp", ascending: false)
            .limit(50)
            .execute()
            .value
        
        // Filter out users who have disabled listening activity visibility
        let filteredResponse = response.filter { history in
            guard let user = history.user else { return false }
            
            // Check privacy settings - if show_listening_activity is false, don't include this user's history
            if let privacySettings = user.privacy_settings,
               !(privacySettings.show_listening_activity ?? true) {
                return false
            }
            
            return true
        }
        
        
        // Add detailed logging to trace artwork URLs
        for (index, history) in filteredResponse.enumerated() {
            if let song = history.song {
                if song.albumArtUrl.hasPrefix("musicKit://") {
                }
            }
        }
        
        // Normalize artwork URLs for songs to fix musicKit:// URL issues
        let normalizedResponse = filteredResponse.map { history in
            guard var song = history.song else { return history }
            
            // Apply artwork URL normalization
            song = normalizeArtworkUrl(for: song)
            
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
        
        // Log results after normalization
        for (index, history) in normalizedResponse.enumerated() {
            if let song = history.song {
            }
        }
        
        return normalizedResponse
    }
    
    /// Normalizes artwork URLs for songs loaded from database
    private func normalizeArtworkUrl(for song: Song) -> Song {
        // If it's a user-specific library URL, we need to normalize it
        if song.albumArtUrl.hasPrefix("musicKit://") {
            // User-specific URLs won't work cross-user, return empty to trigger fallback in UI
            let normalizedSong = Song(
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
            return normalizedSong
        }
        
        // If it's already a public URL, keep it
        return song
    }
    
    // Insert struct matching Supabase schema
    struct ListeningHistoryInsert: Codable {
        let id: String
        let user_id: String
        let song_id: String
        let platform_id: String?
        let timestamp: Date
        let duration_seconds: Int
        let imported_at: Date
        let source: String
        let external_reference: String?
        let album: String
        let artist: String
        let share_type: String
        let share_message: String?
        let is_promoted: Bool
        
        // Default initializer for routine listening
        init(id: String, user_id: String, song_id: String, platform_id: String?, timestamp: Date, duration_seconds: Int, imported_at: Date, source: String, external_reference: String?, album: String, artist: String, share_type: String = "routine", share_message: String? = nil, is_promoted: Bool = false) {
            self.id = id
            self.user_id = user_id
            self.song_id = song_id
            self.platform_id = platform_id
            self.timestamp = timestamp
            self.duration_seconds = duration_seconds
            self.imported_at = imported_at
            self.source = source
            self.external_reference = external_reference
            self.album = album
            self.artist = artist
            self.share_type = share_type
            self.share_message = share_message
            self.is_promoted = is_promoted
        }
    }
    
    // Store a song as recently played
    func storeRecentlyPlayed(_ song: Song, source: String, positionInList: Int? = nil, fetchTimestamp: Date? = nil) async -> Bool {
        
        guard let client = client else {
            print("[Store] client nil; abort")
            return false
        }
        
        // Only count plays longer than 15 seconds
        if song.duration < 15 {
            print("[Store] skip short duration (<15s): \(song.title) dur=\(song.duration)")
            return false
        }
        
        // Only store if playedAt is present
        guard let playedAt = song.playedAt else {
            print("[Store] skip missing playedAt: \(song.title)")
            return false
        }
        
        // Retry logic for failed store operations
        let maxRetries = 3
        var attempt = 0
        
        while attempt < maxRetries {
            attempt += 1
            
            do {
                // Check for cancellation before each attempt
                try Task.checkCancellation()
                
                // First verify the song exists in the songs table
                let songExists = try await musicService.verifySongExists(song: song)
                if !songExists {
                    print("[Store] song not found in DB, storing song first: \(song.title)")
                    try await musicService.storeSong(song)
                    let verifiedAfterStore = try await musicService.verifySongExists(song: song)
                    if !verifiedAfterStore {
                        print("[Store] failed to verify song after store: \(song.title)")
                        if attempt < maxRetries {
                            print("[Store] retrying... (attempt \(attempt + 1)/\(maxRetries))")
                            try await Task.sleep(nanoseconds: UInt64(attempt * 500_000_000)) // 0.5s, 1s, 1.5s
                            continue
                        }
                        return false
                    }
                } else { /* exists */ }
                
                // Get the canonical song ID from the database (in case we found an existing song)
                let canonicalSongId = try await musicService.getCanonicalSongId(for: song)
                
                guard let user = try? await profileService.fetchCurrentUserProfileAsync() else { 
                    print("[Store] no current user profile")
                    if attempt < maxRetries {
                        print("[Store] retrying... (attempt \(attempt + 1)/\(maxRetries))")
                        try await Task.sleep(nanoseconds: UInt64(attempt * 500_000_000))
                        continue
                    }
                    return false
                }
                
                // Resolve the platform_id from the database for reliability instead
                // of relying on hard-coded UUIDs that may be out of date between
                // environments. We cache lookups to keep this call lightweight.
                guard let platformId = await resolvePlatformId(apiIdentifier: source) else {
                    print("[Store] failed to resolve platformId for source=\(source)")
                    if attempt < maxRetries {
                        print("[Store] retrying... (attempt \(attempt + 1)/\(maxRetries))")
                        try await Task.sleep(nanoseconds: UInt64(attempt * 500_000_000))
                        continue
                    }
                    return false
                }
                
                // --- DEDUPLICATION LOGIC (now only for songs with playedAt) ---
                let timestampToCheck = playedAt
                let externalReference = "\(source)-\(user.id)-\(song.spotifyId ?? song.appleMusicId ?? song.id.uuidString)-\(Int(playedAt.timeIntervalSince1970))"
                
                // Check if this exact play has already been recorded
                let exists = try await listeningHistoryExternalReferenceExists(externalReference: externalReference)
                if exists {
                    print("[Store] duplicate by external_reference exists, skipping: ref=\(externalReference)")
                    return true // Return true since this is effectively "stored" (already exists)
                }
                
                // Check if this song was played very recently (within last 30 seconds)
                do {
                    let recentPlays = try await getRecentPlaysForSong(
                        songId: canonicalSongId.uuidString,
                        userId: user.id,
                        withinSeconds: 30
                    )
                    if !recentPlays.isEmpty {
                        print("[Store] duplicate by recent window (30s), skipping: count=\(recentPlays.count)")
                        return true // Return true since this is effectively "stored" (recent duplicate)
                    }
                } catch {
                    // Continue with storing the play even if we can't check recent plays
                    print("[Store] warning: recent plays check failed: \(error.localizedDescription)")
                }
                
                let history = ListeningHistoryInsert(
                    id: UUID().uuidString,
                    user_id: String(describing: user.id),
                    song_id: canonicalSongId.uuidString,
                    platform_id: platformId,
                    timestamp: timestampToCheck,
                    duration_seconds: Int(song.duration),
                    imported_at: Date(),
                    source: "realtime",
                    external_reference: externalReference,
                    album: song.album,
                    artist: song.artist
                )
                
                try await supabaseService.saveListeningHistory(history)
                print("[Store] saved listening history: user=\(user.id) songId=\(canonicalSongId) platformId=\(platformId ?? "nil") ts=\(timestampToCheck.ISO8601Format())")
                return true
                
            } catch let error as NSError {
                if error.domain == "PostgrestError" && error.code == 23505 {
                    // Duplicate play detected, not a fatal error
                    print("[Store] DB duplicate (23505) for externalRef=\(song.title)")
                    return true // Return true since this is effectively "stored" (duplicate in DB)
                } else {
                    print("[Store] error saving listening history (attempt \(attempt)/\(maxRetries)): \(error.domain) code=\(error.code) message=\(error.localizedDescription)")
                    
                    if attempt < maxRetries {
                        print("[Store] retrying... (attempt \(attempt + 1)/\(maxRetries))")
                        try? await Task.sleep(nanoseconds: UInt64(attempt * 500_000_000))
                        continue
                    }
                }
            } catch is CancellationError {
                print("[Store] operation cancelled for: \(song.title)")
                // Don't retry cancelled operations
                return false
            } catch {
                print("[Store] unexpected error in storeRecentlyPlayed (attempt \(attempt)/\(maxRetries)): \(error.localizedDescription)")
                
                if attempt < maxRetries {
                    print("[Store] retrying... (attempt \(attempt + 1)/\(maxRetries))")
                    try? await Task.sleep(nanoseconds: UInt64(attempt * 500_000_000))
                    continue
                }
            }
        }
        
        print("[Store] failed to store after \(maxRetries) attempts: \(song.title)")
        return false
    }

    // Note: storeAppleMusicPlay method removed - now using storeRecentlyPlayed for all platforms

    // --- Persist and use last sync timestamp ---
    private let lastSyncKey = "lastListeningHistorySyncTimestamp"
    private var lastSyncTimestamp: Date? {
        get {
            if let time = UserDefaults.standard.object(forKey: lastSyncKey) as? Double {
                return Date(timeIntervalSince1970: time)
            }
            return nil
        }
        set {
            if let value = newValue {
                UserDefaults.standard.set(value.timeIntervalSince1970, forKey: lastSyncKey)
            }
        }
    }
    
    /// Utility: Reset the last sync timestamp for debugging or full re-sync
    func resetLastSyncTimestamp() {
        UserDefaults.standard.removeObject(forKey: "apple_music_last_sync_timestamp")
        UserDefaults.standard.removeObject(forKey: "spotify_last_sync_timestamp")
    }

    func reset() {
        // Clear all UserDefaults
        UserDefaults.standard.removeObject(forKey: "apple_music_last_seen_id")
        UserDefaults.standard.removeObject(forKey: "apple_music_last_sync_timestamp")
        UserDefaults.standard.removeObject(forKey: lastSeenAppleMusicSongKey)
        UserDefaults.standard.removeObject(forKey: lastSeenAppleMusicSongIDsKey)
        UserDefaults.standard.removeObject(forKey: "spotify_last_sync_timestamp")
        UserDefaults.standard.removeObject(forKey: lastSyncKey)
        UserDefaults.standard.removeObject(forKey: totalSongsKey)

        // Clear in-memory caches
        platformIdCache.removeAll()
        
        // Reset published properties
        totalSongsSynced = 0
        lastSyncDate = nil
    }
    
    // MARK: - Sync Stats Helpers

    private func updateSyncStats(newPlaysCount: Int) {
        guard newPlaysCount > 0 else { return }
        totalSongsSynced += newPlaysCount

        // Persist new total
        UserDefaults.standard.set(totalSongsSynced, forKey: totalSongsKey)

        // Update last sync timestamps
        let now = Date()
        lastSyncDate = now
        lastSyncTimestamp = now
    }
    
    // MARK: - Private Helper Functions
    
    // processAndStoreSong is now redundant and has been removed. 
    // The unified sync logic now calls storeRecentlyPlayed directly.
    
    private func getCurrentUserId() async -> String {
        guard let client = client else {
            return ""
        }
        do {
            let userId = try await profileService.getCurrentUserId()
            return userId.uuidString
        } catch {
            return ""
        }
    }

    // MARK: – Platform ID helpers

    /// Lazily fetches (and caches) the UUID for a given music platform based on
    /// its `api_identifier` column in the `music_platforms` table.
    private func resolvePlatformId(apiIdentifier: String) async -> String? {
        // Return a cached value if we have looked it up before.
        if let cached = platformIdCache[apiIdentifier] {
            return cached
        }

        guard let client = client else {
            return nil
        }

        do {
            let platforms: [MusicPlatform] = try await client.database
                .from("music_platforms")
                .select()
                .eq("api_identifier", value: apiIdentifier)
                .limit(1)
                .execute()
                .value

            guard let platform = platforms.first else {
                return nil
            }

            let idString = platform.id.uuidString
            platformIdCache[apiIdentifier] = idString
            return idString
        } catch {
            return nil
        }
    }

    /// Determine the platform_id that matches the passed‐in `Song`.
    private func resolvePlatformId(for song: Song) async -> String? {
        guard let client = client else {
            return nil
        }
        if song.spotifyId != nil {
            return await resolvePlatformId(apiIdentifier: "spotify")
        } else if song.appleMusicId != nil {
            return await resolvePlatformId(apiIdentifier: "apple_music")
        } else {
            return nil
        }
    }
}




