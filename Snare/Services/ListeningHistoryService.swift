import Foundation
import Combine
import MusicKit
import Supabase

// Add notification name extension
extension Notification.Name {
    static let listeningHistorySynced = Notification.Name("listeningHistorySynced")
}

@MainActor
final class ListeningHistoryService: ObservableObject {
    static let shared = ListeningHistoryService()
    
    // Add sync lock to prevent concurrent syncs
    private var isSyncInProgress = false
    private let syncLock = NSLock()
    
    private let client: SupabaseClient
    private let supabaseService = SupabaseService.shared
    private let profileService = ProfileService.shared
    private let musicService = MusicService.shared
    private let appleMusicService = AppleMusicService.shared
    private let spotifyService = SpotifyService.shared
    private let dateFormatter = ISO8601DateFormatter()
    
    // Cache for platform IDs looked up from the database at runtime. Keyed by the
    // value in `music_platforms.api_identifier` (e.g. "spotify", "apple_music").
    private var platformIdCache: [String: String] = [:]
    
    // TODO: Replace these with your actual UUIDs from the music_platforms table
    private let appleMusicPlatformId = "245d86e8-4d9a-4e6b-8c6c-551b3830f4af"
    private let spotifyPlatformId = "b715612c-4085-45a6-9894-83c77448d6e5"
    
    // MARK: - Sync Stats Tracking
    private let totalSongsKey = "totalSongsSynced"
    
    /// Total number of songs successfully synced and stored for the current user.
    @Published private(set) var totalSongsSynced: Int = 0
    
    /// Timestamp of the most recent successful sync (any platform).
    @Published private(set) var lastSyncDate: Date? = nil
    
    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
        
        dateFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        
        // Load persisted sync stats
        totalSongsSynced = UserDefaults.standard.integer(forKey: totalSongsKey)
        
        if let timestamp = UserDefaults.standard.object(forKey: lastSyncKey) as? Double {
            lastSyncDate = Date(timeIntervalSince1970: timestamp)
        }
    }
    
    // Sync both Spotify and Apple Music history with concurrency protection
    func syncAllPlatforms() async {
        // Check if sync is already in progress
        syncLock.lock()
        if isSyncInProgress {
            print("[DEBUG] Sync already in progress, skipping duplicate request")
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
        
        var totalNewPlays = 0
        
        print("[DEBUG] Starting sync for all platforms")

        totalNewPlays += await performAppleMusicSync()
        totalNewPlays += await performSpotifySync()
        
        print("[DEBUG] Completed sync for all platforms. Total new plays: \(totalNewPlays)")
        
        // Post notification if any new plays were synced
        if totalNewPlays > 0 {
            NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
        }
        
        // Persist stats
        updateSyncStats(newPlaysCount: totalNewPlays)
    }
    
    func fetchCombinedActivityFeed() async throws -> [ListeningHistory] {
        // Fetch friends' activity
        let friendsHistory = try await supabaseService.fetchFriendsListeningActivityAsync()
        
        // Fetch current user's activity
        var currentUserHistory: [ListeningHistory] = []
        if let currentUserID = try? await ProfileService.shared.getCurrentUserId() {
            currentUserHistory = try await supabaseService.fetchListeningHistory(userId: currentUserID, limit: 20)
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
    
    /// Syncs only Apple Music history if the user is authorized.
    func syncAppleMusicHistory() async -> Int {
        // Check if any sync is already in progress
        syncLock.lock()
        if isSyncInProgress {
            print("[DEBUG] Sync already in progress, skipping Apple Music sync request")
            syncLock.unlock()
            return 0
        }
        isSyncInProgress = true
        syncLock.unlock()
        
        defer {
            syncLock.lock()
            isSyncInProgress = false
            syncLock.unlock()
        }
        
        let result = await performAppleMusicSync()
        
        // Post notification if any new plays were synced
        if result > 0 {
            NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
        }
        
        // Persist stats
        updateSyncStats(newPlaysCount: result)
        
        return result
    }
    
    /// Syncs only Spotify history if the user is authorized.
    func syncSpotifyHistory() async -> Int {
        // Check if any sync is already in progress
        syncLock.lock()
        if isSyncInProgress {
            print("[DEBUG] Sync already in progress, skipping Spotify sync request")
            syncLock.unlock()
            return 0
        }
        isSyncInProgress = true
        syncLock.unlock()
        
        defer {
            syncLock.lock()
            isSyncInProgress = false
            syncLock.unlock()
        }
        
        let result = await performSpotifySync()
        
        // Post notification if any new plays were synced
        if result > 0 {
            NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
        }
        
        // Persist stats
        updateSyncStats(newPlaysCount: result)
        
        return result
    }
    
    // MARK: - Internal Sync Methods (no concurrency protection)
    
    private func performAppleMusicSync() async -> Int {
        print("[DEBUG] Starting Apple Music sync")
        guard await AppleMusicAuthService.shared.isAuthorized() else {
            print("[DEBUG] Apple Music not authorized, skipping sync")
            return 0
        }
        
        do {
            let applePlays = try await syncAppleMusic()
            print("[DEBUG] Apple Music sync completed successfully: \(applePlays) new plays")
            return applePlays
        } catch {
            print("[DEBUG] Apple Music sync failed with error: \(error.localizedDescription)")
            return 0
        }
    }
    
    private func performSpotifySync() async -> Int {
        print("[DEBUG] Starting Spotify sync")
        do {
            if let _ = try await SpotifyAuthService.shared.getTokens() {
                print("[DEBUG] Spotify tokens available, proceeding with sync")
                let spotifyPlays = try await syncSpotify()
                print("[DEBUG] Spotify sync completed successfully: \(spotifyPlays) new plays")
                return spotifyPlays
            } else {
                print("[DEBUG] No Spotify tokens available, skipping sync")
                return 0
            }
        } catch {
            print("[DEBUG] Spotify sync failed with error: \(error.localizedDescription)")
            return 0
        }
    }
    
    private func syncAppleMusic() async throws -> Int {
        print("[DEBUG] Apple Music: Starting syncAppleMusic")
        var newPlaysCount = 0
        
        // Get recently played songs from Apple Music (now with estimated timestamps)
        let recentlyPlayed = try await AppleMusicService.shared.getRecentlyPlayed(limit: 30)
        print("[DEBUG] Apple Music: Fetched \(recentlyPlayed.count) tracks from API")
        
        let lastSeenId = UserDefaults.standard.string(forKey: "apple_music_last_seen_id")
        print("[DEBUG] Apple Music: Last seen ID from UserDefaults: \(lastSeenId ?? "none")")
        
        var newSongs: [Song] = []

        if lastSeenId == nil {
            print("[DEBUG] Apple Music: First sync - processing all \(recentlyPlayed.count) tracks")
            // First sync: insert all with estimated timestamps
            newSongs = recentlyPlayed
        } else {
            // Find the index of the last seen song
            var lastSeenIndex = -1
            for (index, song) in recentlyPlayed.enumerated() {
                let songId = song.appleMusicId ?? song.id.uuidString
                print("[DEBUG] Apple Music: Checking song \(index): \(song.title) - ID: \(songId)")
                if songId == lastSeenId {
                    lastSeenIndex = index
                    print("[DEBUG] Apple Music: Found last seen song at index \(index)")
                    break
                }
            }
            
            if lastSeenIndex == -1 {
                print("[DEBUG] Apple Music: Last seen song not found - processing all \(recentlyPlayed.count) tracks")
                // Last seen song not found, insert all (might be from a different device/time)
                newSongs = recentlyPlayed
            } else {
                print("[DEBUG] Apple Music: Last seen at index \(lastSeenIndex), processing \(lastSeenIndex) new tracks")
                // Insert songs that come before the last seen song (more recent songs are at the beginning)
                newSongs = Array(recentlyPlayed[..<lastSeenIndex])
            }
        }
        
        print("[DEBUG] Apple Music: Will process \(newSongs.count) new songs")
        
        // Store new songs using the regular storeRecentlyPlayed method since songs now have playedAt
        for (index, song) in newSongs.enumerated() {
            print("[DEBUG] Apple Music: Processing song \(index + 1)/\(newSongs.count): \(song.title)")
            await storeRecentlyPlayed(song, source: "apple_music")
            newPlaysCount += 1
        }
        
        // Update last seen ID to the most recent song (first in the list)
        if let firstSong = recentlyPlayed.first {
            let firstSongId = firstSong.appleMusicId ?? firstSong.id.uuidString
            UserDefaults.standard.set(firstSongId, forKey: "apple_music_last_seen_id")
            print("[DEBUG] Apple Music: Updated last seen ID to: \(firstSongId)")
        }
        
        print("[DEBUG] Apple Music: Sync completed with \(newPlaysCount) new plays")
        return newPlaysCount
    }
    
    // Spotify sync method
    private func syncSpotify() async throws -> Int {
        var newPlaysCount = 0
        
        // Get recently played songs from Spotify
        let recentlyPlayed = try await SpotifyService.shared.getRecentlyPlayed(limit: 50)
        
        // Filter to only new songs since last sync
        let lastSyncTimestamp = UserDefaults.standard.object(forKey: "spotify_last_sync_timestamp") as? Date
        let newSongs = recentlyPlayed.filter { song in
            guard let playedAt = song.playedAt else { 
                return false 
            }
            let isNew = lastSyncTimestamp == nil || playedAt > lastSyncTimestamp!
            return isNew
        }
        
        // Store new songs and their listening history
        for song in newSongs {
            do {
                try await processAndStoreSong(song)
                newPlaysCount += 1
            } catch {
                // Failed to store song or play, continue with next
            }
        }
        
        // Update last sync timestamp to the timestamp of the most recent track from this fetch
        if let mostRecentSong = recentlyPlayed.first, let mostRecentPlayedAt = mostRecentSong.playedAt {
            UserDefaults.standard.set(mostRecentPlayedAt, forKey: "spotify_last_sync_timestamp")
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
    private func setLastSeenAppleMusicSongId(_ songId: String) {
        let lastSeen = LastSeenSong(songId: songId)
        if let data = try? JSONEncoder().encode(lastSeen) {
            UserDefaults.standard.set(data, forKey: lastSeenAppleMusicSongKey)
        }
    }
    func resetAppleMusicHeuristicCache() {
        UserDefaults.standard.removeObject(forKey: "apple_music_last_seen_id")
        UserDefaults.standard.removeObject(forKey: "apple_music_last_sync_timestamp")
    }
    

    
    // MARK: - Listening History Database Operations
    
    /// Checks if a listening history entry exists for a given user, song, and timestamp
    func listeningHistoryExists(userId: String, songId: UUID, timestamp: Date) async throws -> Bool {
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
        return try await musicService.getRecentSongs(limit: limit)
    }
    
    /// Get listening history for a specific date range
    /// - Parameters:
    ///   - startDate: Start date of the range
    ///   - endDate: End date of the range
    /// - Returns: Array of songs played in the date range
    func getHistoryForDateRange(startDate: Date, endDate: Date) async throws -> [Song] {
        return try await musicService.getSongsInDateRange(startDate: startDate, endDate: endDate)
    }
    
    /// Get listening history for a specific artist
    /// - Parameter artist: Name of the artist
    /// - Returns: Array of songs by the artist
    func getHistoryForArtist(_ artist: String) async throws -> [Song] {
        return try await musicService.getSongsByArtist(artist)
    }
    
    /// Get listening history for a specific album
    /// - Parameter album: Name of the album
    /// - Returns: Array of songs from the album
    func getHistoryForAlbum(_ album: String) async throws -> [Song] {
        return try await musicService.getSongsByAlbum(album)
    }
    
    func getRecentActivityForUsers(userIds: [UUID]) async throws -> [ListeningHistory] {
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
        
        print("✅ [ListeningHistoryService] Fetched \(response.count) items from the database.")
        
        // Add detailed logging to trace artwork URLs
        for (index, history) in response.enumerated() {
            if let song = history.song {
                print("🔍 [ListeningHistoryService] Item \(index): '\(song.title)' by '\(song.artist)' - URL: '\(song.albumArtUrl.prefix(100))...'")
                if song.albumArtUrl.hasPrefix("musicKit://") {
                    print("🚨 [ListeningHistoryService] Found musicKit URL that needs normalization!")
                }
            }
        }
        
        // Normalize artwork URLs for songs to fix musicKit:// URL issues
        let normalizedResponse = response.map { history in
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
        print("🔄 [ListeningHistoryService] After normalization:")
        for (index, history) in normalizedResponse.enumerated() {
            if let song = history.song {
                print("🔍 [ListeningHistoryService] Normalized Item \(index): '\(song.title)' - URL: '\(song.albumArtUrl.isEmpty ? "EMPTY" : song.albumArtUrl.prefix(100).description + "...")'")
            }
        }
        
        return normalizedResponse
    }
    
    /// Normalizes artwork URLs for songs loaded from database
    private func normalizeArtworkUrl(for song: Song) -> Song {
        // If it's a user-specific library URL, we need to normalize it
        if song.albumArtUrl.hasPrefix("musicKit://") {
            print("🔄 [ListeningHistoryService] Normalizing user-specific Apple Music URL for song: \(song.title)")
            print("🔄 [ListeningHistoryService] Original URL: \(song.albumArtUrl)")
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
                playedAt: song.playedAt
            )
            print("🔄 [ListeningHistoryService] Normalized URL: '\(normalizedSong.albumArtUrl)' (should be empty)")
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
    func storeRecentlyPlayed(_ song: Song, source: String, positionInList: Int? = nil, fetchTimestamp: Date? = nil) async {
        print("[DEBUG] ==========================================")
        print("[DEBUG] STORE: Attempting to store recently played song:")
        print("[DEBUG] STORE:   Title: '\(song.title)'")
        print("[DEBUG] STORE:   Artist: '\(song.artist)'")
        print("[DEBUG] STORE:   Source: \(source)")
        print("[DEBUG] STORE:   Duration: \(song.duration)s")
        print("[DEBUG] STORE:   PlayedAt: \(song.playedAt?.description ?? "nil")")
        print("[DEBUG] STORE:   Apple Music ID: \(song.appleMusicId ?? "nil")")
        print("[DEBUG] STORE:   Spotify ID: \(song.spotifyId ?? "nil")")
        
        // Only count plays longer than 15 seconds
        if song.duration < 15 {
            print("[DEBUG] STORE: ❌ SKIPPING - Song too short (< 15s): \(song.title)")
            return
        }
        print("[DEBUG] STORE: ✅ Duration check passed")
        
        // Only store if playedAt is present
        guard let playedAt = song.playedAt else {
            print("[DEBUG] STORE: ❌ SKIPPING - No playedAt timestamp: \(song.title)")
            return
        }
        print("[DEBUG] STORE: ✅ PlayedAt check passed: \(playedAt)")
        
        print("[DEBUG] STORE: ✅ All initial checks passed, proceeding to store...")
        
        do {
            // First verify the song exists in the songs table
            print("[DEBUG] Checking if song exists in database...")
            let songExists = try await musicService.verifySongExists(song: song)
            if !songExists {
                print("[DEBUG] Song doesn't exist, storing in database...")
                try await musicService.storeSong(song)
                let verifiedAfterStore = try await musicService.verifySongExists(song: song)
                if !verifiedAfterStore {
                    print("[DEBUG] Failed to store song in database, aborting")
                    return
                }
                print("[DEBUG] Song successfully stored in database")
            } else {
                print("[DEBUG] Song already exists in database")
            }
            
            // Get the canonical song ID from the database (in case we found an existing song)
            let canonicalSongId = try await musicService.getCanonicalSongId(for: song)
            print("[DEBUG] Using canonical song ID: \(canonicalSongId.uuidString)")
            
            guard let user = try? await profileService.fetchCurrentUserProfileAsync() else { 
                print("[DEBUG] Failed to get current user profile, aborting")
                return 
            }
            print("[DEBUG] Got user profile: \(user.id)")
            
            // Resolve the platform_id from the database for reliability instead
            // of relying on hard-coded UUIDs that may be out of date between
            // environments. We cache lookups to keep this call lightweight.
            guard let platformId = await resolvePlatformId(apiIdentifier: source) else {
                print("[DEBUG] STORE: ❌ Failed to resolve platform_id for source \(source). Skipping save.")
                return
            }
            print("[DEBUG] Using platform ID: \(platformId)")
            
            // --- DEDUPLICATION LOGIC (now only for songs with playedAt) ---
            let timestampToCheck = playedAt
            let externalReference = "\(source)-\(user.id)-\(song.spotifyId ?? song.appleMusicId ?? song.id.uuidString)-\(Int(playedAt.timeIntervalSince1970))"
            print("[DEBUG] External reference: \(externalReference)")
            
            // Check if this exact play has already been recorded
            let exists = try await listeningHistoryExternalReferenceExists(externalReference: externalReference)
            if exists {
                print("[DEBUG] Play already exists with this external reference, skipping")
                return
            }
            print("[DEBUG] Play doesn't exist yet, continuing...")
            
            // Check if this song was played very recently (within last 30 seconds)
            do {
                let recentPlays = try await getRecentPlaysForSong(
                    songId: canonicalSongId.uuidString,
                    userId: user.id,
                    withinSeconds: 30
                )
                if !recentPlays.isEmpty {
                    return
                }
            } catch {
                // Continue with storing the play even if we can't check recent plays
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
            do {
                try await supabaseService.saveListeningHistory(history)
                print("[DEBUG] STORE: ✅ Successfully stored listening history for: \(song.title)")
                print("[DEBUG] STORE: ==========================================")
            } catch let error as NSError {
                if error.domain == "PostgrestError" && error.code == 23505 {
                    print("[DEBUG] STORE: ⚠️ Duplicate play detected (not fatal): \(song.title)")
                    // Duplicate play detected, not a fatal error
                } else {
                    print("[DEBUG] STORE: ❌ Failed to store listening history: \(error.localizedDescription)")
                    // Failed to store recently played song
                }
                print("[DEBUG] STORE: ==========================================")
            }
        } catch {
            print("[DEBUG] STORE: ❌ Failed in outer try block: \(error.localizedDescription)")
            print("[DEBUG] STORE: ==========================================")
            // Failed to store recently played song
        }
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
    
    private func processAndStoreSong(_ song: Song) async throws {
        // Skip songs with duration less than 15 seconds (likely skips)
        if song.duration < 15 {
            return
        }
        // Skip songs without playedAt timestamp
        guard let playedAt = song.playedAt else {
            return
        }
        // Check if song exists in database, if not store it first
        let songExists = try await MusicService.shared.verifySongExists(song: song)
        if !songExists {
            try await MusicService.shared.storeSong(song)
            let verified = try await MusicService.shared.verifySongExists(song: song)
            if !verified {
                return
            }
        }
        
        // Get the canonical song ID from the database (in case we found an existing song)
        let canonicalSongId = try await MusicService.shared.getCanonicalSongId(for: song)
        
        // Get user ID
        let userId = await getCurrentUserId()
        // Create external reference for deduplication
        let externalReference: String
        if let appleMusicId = song.appleMusicId, !appleMusicId.isEmpty {
            externalReference = "apple_music:\(appleMusicId):\(playedAt.timeIntervalSince1970)"
        } else if let spotifyId = song.spotifyId, !spotifyId.isEmpty {
            externalReference = "spotify:\(spotifyId):\(playedAt.timeIntervalSince1970)"
        } else {
            let hashInput = "\(song.id.uuidString):\(song.album):\(song.artist):\(Int(playedAt.timeIntervalSince1970 / 60))"
            let hash = hashInput.data(using: .utf8)?.base64EncodedString() ?? hashInput
            externalReference = "hash:\(hash)"
        }
        // Check if this exact play already exists
        let exists = try await listeningHistoryExternalReferenceExists(externalReference: externalReference)
        if exists {
            return
        }
        // Check for recent plays of the same song to avoid duplicates from rapid refreshes
        do {
            let recentPlays = try await getRecentPlaysForSong(
                songId: canonicalSongId.uuidString,
                userId: userId,
                withinSeconds: 300 // 5 minutes
            )
            if !recentPlays.isEmpty {
                return
            }
        } catch {
            // Continue processing even if recent plays check fails
        }
        // Store the listening history entry
        guard let platformId = await resolvePlatformId(for: song) else {
            print("[DEBUG] ❌ Unable to determine platform_id for song \(song.title). Skipping play event save.")
            return
        }
        let listeningHistory = ListeningHistoryInsert(
            id: UUID().uuidString,
            user_id: userId,
            song_id: canonicalSongId.uuidString,
            platform_id: platformId,
            timestamp: playedAt,
            duration_seconds: Int(song.duration),
            imported_at: Date(),
            source: "realtime",
            external_reference: externalReference,
            album: song.album,
            artist: song.artist
        )
        do {
            try await supabaseService.saveListeningHistory(listeningHistory)
        } catch {
            print("❌ Failed to insert listening history for \(song.title): \(error)")
            throw error
        }
    }
    
    private func getCurrentUserId() async -> String {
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

        do {
            let platforms: [MusicPlatform] = try await client.database
                .from("music_platforms")
                .select()
                .eq("api_identifier", value: apiIdentifier)
                .limit(1)
                .execute()
                .value

            guard let platform = platforms.first else {
                print("[DEBUG] Could not find music_platforms row with api_identifier=\(apiIdentifier)")
                return nil
            }

            let idString = platform.id.uuidString
            platformIdCache[apiIdentifier] = idString
            return idString
        } catch {
            print("[DEBUG] Error fetching platform ID for \(apiIdentifier): \(error)")
            return nil
        }
    }

    /// Determine the platform_id that matches the passed‐in `Song`.
    private func resolvePlatformId(for song: Song) async -> String? {
        if song.spotifyId != nil {
            return await resolvePlatformId(apiIdentifier: "spotify")
        } else if song.appleMusicId != nil {
            return await resolvePlatformId(apiIdentifier: "apple_music")
        } else {
            return nil
        }
    }
}

// MARK: - Spotify API Response Types

struct SpotifyRecentlyPlayedResponse: Codable {
    let items: [SpotifyPlayHistoryObject]
}

struct SpotifyPlayHistoryObject: Codable {
    let track: SpotifyTrackObject
    let playedAt: String
    
    enum CodingKeys: String, CodingKey {
        case track
        case playedAt = "played_at"
    }
}

struct SpotifyTrackObject: Codable {
    let id: String
    let name: String
    let durationMs: Int
    let artists: [SpotifyArtistObject]
    let album: SpotifyAlbumObject
    let previewUrl: String?
    let externalUrls: [String: String]?
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case durationMs = "duration_ms"
        case artists
        case album
        case previewUrl = "preview_url"
        case externalUrls = "external_urls"
    }
}

struct SpotifyArtistObject: Codable {
    let id: String
    let name: String
}

struct SpotifyAlbumObject: Codable {
    let id: String
    let name: String
    let artists: [SpotifyArtistObject]?
    let images: [SpotifyImageObject]
    let genres: [String]?
    let releaseDate: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case artists
        case images
        case genres
        case releaseDate = "release_date"
    }
}

struct SpotifyImageObject: Codable {
    let url: String
    let width: Int?
    let height: Int?
}


