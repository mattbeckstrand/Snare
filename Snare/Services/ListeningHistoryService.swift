import Foundation
import Combine
import MusicKit
import Supabase

// Add notification name extension
extension Notification.Name {
    static let listeningHistorySynced = Notification.Name("listeningHistorySynced")
}

@MainActor
final class ListeningHistoryService {
    static let shared = ListeningHistoryService()
    
    private let client: SupabaseClient
    private let supabaseService = SupabaseService.shared
    private let profileService = ProfileService.shared
    private let musicService = MusicService.shared
    private let appleMusicService = AppleMusicService.shared
    private let spotifyService = SpotifyService.shared
    private let dateFormatter = ISO8601DateFormatter()
    
    // TODO: Replace these with your actual UUIDs from the music_platforms table
    private let appleMusicPlatformId = "245d86e8-4d9a-4e6b-8c6c-551b3830f4af"
    private let spotifyPlatformId = "b715612c-4085-45a6-9894-83c77448d6e5"
    
    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
        
        dateFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        // Load last sync timestamp from UserDefaults
        if let timestamp = UserDefaults.standard.object(forKey: "lastSyncTimestamp") as? Date {
            lastSyncTimestamp = timestamp
        }
    }
    
    // Sync both Spotify and Apple Music history
    func syncAllPlatforms() async {
        print("[DEBUG] Starting syncAllPlatforms")
        var totalNewPlays = 0

        totalNewPlays += await syncAppleMusicHistory()
        totalNewPlays += await syncSpotifyHistory()

        print("[DEBUG] Total new plays inserted: \(totalNewPlays)")
        print("[DEBUG] Finished syncAllPlatforms")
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
        guard await AppleMusicAuthService.shared.isAuthorized() else {
            print("[DEBUG] Skipping Apple Music sync: not authorized.")
            return 0
        }
        
        do {
            let applePlays = try await syncAppleMusic()
            print("[DEBUG] Apple Music sync fetched \(applePlays) new plays.")
            NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
            return applePlays
        } catch {
            print("[DEBUG] Error during Apple Music sync: \(error.localizedDescription)")
            return 0
        }
    }
    
    /// Syncs only Spotify history if the user is authorized.
    func syncSpotifyHistory() async -> Int {
        do {
            if let _ = try await SpotifyAuthService.shared.getTokens() {
                let spotifyPlays = try await syncSpotify()
                print("[DEBUG] Spotify sync fetched \(spotifyPlays) new plays.")
                NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
                return spotifyPlays
            } else {
                print("[DEBUG] Skipping Spotify sync: not authorized or token expired.")
                return 0
            }
        } catch {
            print("[DEBUG] Error checking Spotify tokens: \(error.localizedDescription)")
            return 0
        }
    }
    
    // Example Apple Music sync method with debug logging
    private func syncAppleMusic() async throws -> Int {
        print("[DEBUG] Starting Apple Music sync")
        var newPlaysCount = 0
        
        // Get recently played songs from Apple Music
        let recentlyPlayed = try await AppleMusicService.shared.getRecentlyPlayed(limit: 30)
        print("[DEBUG] Apple Music fetched \(recentlyPlayed.count) plays from API")
        
        let lastSeenId = UserDefaults.standard.string(forKey: "apple_music_last_seen_id")
        print("[DEBUG] lastSeenId: \(lastSeenId ?? "nil")")
        var newSongs: [Song] = []

        if lastSeenId == nil {
            // First sync: insert all
            newSongs = recentlyPlayed
            print("[DEBUG] No lastSeenId, treating all \(recentlyPlayed.count) as new")
        } else {
            // Find the index of the last seen song
            var lastSeenIndex = -1
            for (index, song) in recentlyPlayed.enumerated() {
                let songId = song.appleMusicId ?? song.id.uuidString
                if songId == lastSeenId {
                    lastSeenIndex = index
                    print("[DEBUG] Found lastSeenId at index \(index): \(song.title)")
                    break
                }
            }
            
            if lastSeenIndex == -1 {
                // Last seen song not found, insert all (might be from a different device/time)
                newSongs = recentlyPlayed
                print("[DEBUG] LastSeenId not found in recent plays, treating all \(recentlyPlayed.count) as new")
            } else {
                // Insert songs that come before the last seen song (more recent songs are at the beginning)
                newSongs = Array(recentlyPlayed[..<lastSeenIndex])
                print("[DEBUG] Found \(newSongs.count) new songs before lastSeenId at index \(lastSeenIndex)")
            }
        }
        
        print("[DEBUG] About to process \(newSongs.count) new songs")
        
        // Store new songs and their listening history
        for song in newSongs {
            print("[DEBUG] Processing Apple Music play: \(song.title)")
            await storeAppleMusicPlay(song)
            newPlaysCount += 1
            print("[DEBUG] Incremented newPlaysCount to: \(newPlaysCount)")
        }
        
        // Update last seen ID to the most recent song (first in the list)
        if let firstSong = recentlyPlayed.first {
            let firstSongId = firstSong.appleMusicId ?? firstSong.id.uuidString
            UserDefaults.standard.set(firstSongId, forKey: "apple_music_last_seen_id")
            print("[DEBUG] Updated lastSeenId to: \(firstSongId) (\(firstSong.title))")
        }
        print("[DEBUG] Finished Apple Music sync, inserted \(newPlaysCount) new plays")
        return newPlaysCount
    }
    
    // Example Spotify sync method with debug logging
    private func syncSpotify() async throws -> Int {
        print("[DEBUG] Starting Spotify sync")
        var newPlaysCount = 0
        
        // Get recently played songs from Spotify
        let recentlyPlayed = try await SpotifyService.shared.getRecentlyPlayed(limit: 50)
        print("[DEBUG] Spotify fetched \(recentlyPlayed.count) plays from API")
        
        // Filter to only new songs since last sync
        let lastSyncTimestamp = UserDefaults.standard.object(forKey: "spotify_last_sync_timestamp") as? Date
        print("[DEBUG] Last sync timestamp: \(lastSyncTimestamp?.description ?? "nil")")
        let newSongs = recentlyPlayed.filter { song in
            guard let playedAt = song.playedAt else { 
                print("[DEBUG] Song \(song.title) has no playedAt timestamp")
                return false 
            }
            let isNew = lastSyncTimestamp == nil || playedAt > lastSyncTimestamp!
            print("[DEBUG] Song \(song.title) playedAt: \(playedAt), isNew: \(isNew)")
            return isNew
        }
        print("[DEBUG] Filtered to \(newSongs.count) new songs out of \(recentlyPlayed.count) total")
        
        // Store new songs and their listening history
        for song in newSongs {
            print("[DEBUG] Considering Spotify play: \(song.title)")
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
            print("[DEBUG] Updated Spotify last sync timestamp to: \(mostRecentPlayedAt.description)")
        }
        
        print("[DEBUG] Finished Spotify sync, inserted \(newPlaysCount) new plays")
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
    
    /// Reset Apple Music last seen ID to force a full re-sync
    func resetAppleMusicLastSeenId() {
        UserDefaults.standard.removeObject(forKey: "apple_music_last_seen_id")
        print("[DEBUG] Reset Apple Music lastSeenId")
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
    }
    
    // Store a song as recently played
    func storeRecentlyPlayed(_ song: Song, source: String, positionInList: Int? = nil, fetchTimestamp: Date? = nil) async {
        // Only count plays longer than 15 seconds
        if song.duration < 15 {
            return
        }
        // Only store if playedAt is present
        guard let playedAt = song.playedAt else {
            return
        }
        
        do {
            // First verify the song exists in the songs table
            let songExists = try await musicService.verifySongExists(song: song)
            if !songExists {
                try await musicService.storeSong(song)
                let verifiedAfterStore = try await musicService.verifySongExists(song: song)
                if !verifiedAfterStore {
                    return
                }
            }
            guard let user = try? await profileService.fetchCurrentUserProfileAsync() else { return }
            let platformId: String
            if source == "apple_music" {
                platformId = appleMusicPlatformId
            } else if source == "spotify" {
                platformId = spotifyPlatformId
            } else {
                platformId = "unknown"
            }
            // --- DEDUPLICATION LOGIC (now only for songs with playedAt) ---
            let timestampToCheck = playedAt
            let externalReference = "\(source)-\(user.id)-\(song.spotifyId ?? song.appleMusicId ?? song.id.uuidString)-\(Int(playedAt.timeIntervalSince1970))"
            
            // Check if this exact play has already been recorded
            let exists = try await listeningHistoryExternalReferenceExists(externalReference: externalReference)
            if exists {
                return
            }
            // Check if this song was played very recently (within last 30 seconds)
            do {
                let recentPlays = try await getRecentPlaysForSong(
                    songId: song.id.uuidString,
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
                song_id: song.id.uuidString,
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
            } catch let error as NSError {
                if error.domain == "PostgrestError" && error.code == 23505 {
                    // Duplicate play detected, not a fatal error
                } else {
                    // Failed to store recently played song
                }
            }
        } catch {
            // Failed to store recently played song
        }
    }

    // Store an Apple Music play (without requiring playedAt)
    private func storeAppleMusicPlay(_ song: Song) async {
        print("[DEBUG] storeAppleMusicPlay called for: \(song.title)")
        
        // Only count plays longer than 15 seconds
        if song.duration < 15 {
            print("[DEBUG] Skipping Apple Music song (duration < 15s): \(song.title)")
            return
        }
        
        do {
            print("[DEBUG] Checking if song exists in DB: \(song.title)")
            // First verify the song exists in the songs table
            let songExists = try await musicService.verifySongExists(song: song)
            print("[DEBUG] Song exists in DB: \(songExists) for: \(song.title)")
            
            if !songExists {
                print("[DEBUG] Apple Music song does not exist in DB, storing: \(song.title)")
                try await musicService.storeSong(song)
                let verifiedAfterStore = try await musicService.verifySongExists(song: song)
                print("[DEBUG] Song stored, verify result: \(verifiedAfterStore) for: \(song.title)")
                if !verifiedAfterStore {
                    print("[DEBUG] Failed to verify Apple Music song after storage: \(song.title)")
                    return
                }
            }
            
            print("[DEBUG] Fetching current user for: \(song.title)")
            guard let user = try? await profileService.fetchCurrentUserProfileAsync() else { 
                print("[DEBUG] No user found for Apple Music play: \(song.title)")
                return 
            }
            print("[DEBUG] Found user: \(user.id) for song: \(song.title)")
            
            let currentTimestamp = Date()
            let externalReference = "apple_music-\(user.id)-\(song.appleMusicId ?? song.id.uuidString)-\(Int(currentTimestamp.timeIntervalSince1970))"
            print("[DEBUG] Created external reference: \(externalReference) for: \(song.title)")
            
            // Check if this exact play has already been recorded
            print("[DEBUG] Checking if play already exists for: \(song.title)")
            let exists = try await listeningHistoryExternalReferenceExists(externalReference: externalReference)
            print("[DEBUG] Play already exists: \(exists) for: \(song.title)")
            if exists {
                print("[DEBUG] Apple Music play already exists: \(song.title)")
                return
            }
            
            // Check if this song was played very recently (within last 5 minutes)
            print("[DEBUG] Checking recent plays for: \(song.title)")
            do {
                let recentPlays = try await getRecentPlaysForSong(
                    songId: song.id.uuidString,
                    userId: user.id,
                    withinSeconds: 300
                )
                print("[DEBUG] Recent plays count: \(recentPlays.count) for: \(song.title)")
                if !recentPlays.isEmpty {
                    print("[DEBUG] Apple Music song played recently, skipping: \(song.title)")
                    return
                }
            } catch {
                print("[DEBUG] Error checking recent plays for \(song.title): \(error)")
                // Continue with storing the play even if we can't check recent plays
            }
            
            print("[DEBUG] Creating ListeningHistoryInsert for: \(song.title)")
            let history = ListeningHistoryInsert(
                id: UUID().uuidString,
                user_id: String(describing: user.id),
                song_id: song.id.uuidString,
                platform_id: appleMusicPlatformId,
                timestamp: currentTimestamp,
                duration_seconds: Int(song.duration),
                imported_at: Date(),
                source: "realtime",
                external_reference: externalReference,
                album: song.album,
                artist: song.artist
            )
            
            print("[DEBUG] About to save listening history for: \(song.title)")
            try await supabaseService.saveListeningHistory(history)
            print("[DEBUG] Successfully stored Apple Music play: \(song.title)")
            
        } catch {
            print("[DEBUG] Failed to store Apple Music play: \(song.title), error: \(error)")
        }
    }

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
    
    // MARK: - Private Helper Functions
    
    private func processAndStoreSong(_ song: Song) async throws {
        // Skip songs with duration less than 15 seconds (likely skips)
        if song.duration < 15 {
            print("[DEBUG] Skipping song (duration < 15s): \(song.title)")
            return
        }
        // Skip songs without playedAt timestamp
        guard let playedAt = song.playedAt else {
            print("[DEBUG] Skipping song (no playedAt): \(song.title)")
            return
        }
        // Check if song exists in database, if not store it first
        let songExists = try await MusicService.shared.verifySongExists(song: song)
        if !songExists {
            print("[DEBUG] Song does not exist in DB, storing: \(song.title)")
            try await MusicService.shared.storeSong(song)
            let verified = try await MusicService.shared.verifySongExists(song: song)
            print("[DEBUG] Song stored, verify result: \(verified)")
            if !verified {
                print("[DEBUG] Failed to verify song after storage: \(song.title)")
                return
            }
        }
        // Get user ID
        let userId = await getCurrentUserId()
        print("[DEBUG] Using userId: \(userId) for song: \(song.title)")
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
        print("[DEBUG] externalReferenceExists for \(song.title): \(exists)")
        if exists {
            print("[DEBUG] Skipping (already exists by externalReference): \(song.title)")
            return
        }
        // Check for recent plays of the same song to avoid duplicates from rapid refreshes
        do {
            let recentPlays = try await getRecentPlaysForSong(
                songId: song.id.uuidString,
                userId: userId,
                withinSeconds: 300 // 5 minutes
            )
            print("[DEBUG] recentPlays count for \(song.title): \(recentPlays.count)")
            if !recentPlays.isEmpty {
                print("[DEBUG] Skipping (recent play exists): \(song.title)")
                return
            }
        } catch {
            print("[DEBUG] Error checking recent plays for \(song.title): \(error)")
        }
        // Store the listening history entry
        let listeningHistory = ListeningHistoryInsert(
            id: UUID().uuidString,
            user_id: userId,
            song_id: song.id.uuidString,
            platform_id: getPlatformId(for: song),
            timestamp: playedAt,
            duration_seconds: Int(song.duration),
            imported_at: Date(),
            source: "realtime",
            external_reference: externalReference,
            album: song.album,
            artist: song.artist
        )
        print("[DEBUG] Attempting to insert listening history: userId=\(listeningHistory.user_id), songId=\(listeningHistory.song_id), timestamp=\(listeningHistory.timestamp)")
        do {
            try await supabaseService.saveListeningHistory(listeningHistory)
            print("[DEBUG] Successfully inserted listening history for song: \(song.title)")
        } catch {
            print("[DEBUG] Error inserting listening history for song: \(song.title): \(error)")
            throw error
        }
    }
    
    private func getCurrentUserId() async -> String {
        do {
            let userId = try await profileService.getCurrentUserId()
            return userId.uuidString
        } catch {
            print("[DEBUG] Error getting current user ID: \(error)")
            return ""
        }
    }

    private func getPlatformId(for song: Song) -> String {
        if song.spotifyId != nil {
            return spotifyPlatformId
        } else if song.appleMusicId != nil {
            return appleMusicPlatformId
        } else {
            return spotifyPlatformId // Default to Spotify for now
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
    let images: [SpotifyImageObject]
    let genres: [String]?
    let releaseDate: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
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


