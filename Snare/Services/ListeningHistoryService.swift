import Foundation
import Combine
import MusicKit

// Add notification name extension
extension Notification.Name {
    static let listeningHistorySynced = Notification.Name("listeningHistorySynced")
}

@MainActor
final class ListeningHistoryService {
    static let shared = ListeningHistoryService()
    
    private let supabaseService = SupabaseService.shared
    private let appleMusicService = AppleMusicService.shared
    private let spotifyService = SpotifyService.shared
    private let dateFormatter = ISO8601DateFormatter()
    
    // TODO: Replace these with your actual UUIDs from the music_platforms table
    private let appleMusicPlatformId = "245d86e8-4d9a-4e6b-8c6c-551b3830f4af"
    private let spotifyPlatformId = "b715612c-4085-45a6-9894-83c77448d6e5"
    
    private init() {
        dateFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        // Load last sync timestamp from UserDefaults
        if let timestamp = UserDefaults.standard.object(forKey: "lastSyncTimestamp") as? Date {
            lastSyncTimestamp = timestamp
        }
    }
    
    // Sync both Spotify and Apple Music history
    func syncAllPlatforms() async {
        let platformAuth = MusicPlatformAuthViewModel.shared
        var didSync = false
        if platformAuth.isAppleMusicAuthorized {
            do {
                try await self.syncAppleMusicHistory()
                didSync = true
            } catch {
                // Apple Music sync failed silently
            }
        }
        if platformAuth.isSpotifyAuthorized {
            do {
                try await self.syncSpotifyHistory()
                didSync = true
            } catch {
                // Spotify sync failed silently
            }
        }
        if !didSync {
            // No music platform is authorized. Skipping sync.
        }
        NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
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

    /// Sync Apple Music listening history using heuristics
    func syncAppleMusicHistory() async throws {
        guard await AppleMusicAuthService.shared.isAuthorized() else {
            return
        }
        
        // Get recently played songs from Apple Music
        let recentlyPlayed = try await AppleMusicService.shared.getRecentlyPlayed(limit: 100)
        
        // Get the last seen song ID from UserDefaults
        let lastSeenId = UserDefaults.standard.string(forKey: "apple_music_last_seen_id")
        
        // Filter to only new songs since last sync
        var newSongs: [Song] = []
        var reachedLastSeen = false
        
        for song in recentlyPlayed {
            let songId = song.appleMusicId ?? song.id.uuidString
            
            if let lastSeenId = lastSeenId, songId == lastSeenId {
                reachedLastSeen = true
                break
            }
            
            if reachedLastSeen {
                newSongs.append(song)
            }
        }
        
        // Store new songs and their listening history
        for song in newSongs {
            do {
                try await processAndStoreSong(song)
            } catch {
                // Failed to store song or play, continue with next
            }
        }
        
        // Update last seen ID if we have songs
        if let firstSong = recentlyPlayed.first {
            let firstSongId = firstSong.appleMusicId ?? firstSong.id.uuidString
            UserDefaults.standard.set(firstSongId, forKey: "apple_music_last_seen_id")
        }
    }
    
    /// Sync Spotify listening history
    func syncSpotifyHistory() async throws {
        guard SpotifyAuthService.shared.getTokens() != nil else {
            return
        }
        
        // Get recently played songs from Spotify
        let recentlyPlayed = try await SpotifyService.shared.getRecentlyPlayed(limit: 100)
        
        // Filter to only new songs since last sync
        let lastSyncTimestamp = UserDefaults.standard.object(forKey: "spotify_last_sync_timestamp") as? Date
        let newSongs = recentlyPlayed.filter { song in
            guard let playedAt = song.playedAt else { return false }
            return lastSyncTimestamp == nil || playedAt > lastSyncTimestamp!
        }
        
        // Store new songs and their listening history
        for song in newSongs {
            do {
                try await processAndStoreSong(song)
            } catch {
                // Failed to store song or play, continue with next
            }
        }
        
        // Update last sync timestamp
        UserDefaults.standard.set(Date(), forKey: "spotify_last_sync_timestamp")
    }
    
    /// Get recent listening history from all platforms
    /// - Parameter limit: Maximum number of items to return
    /// - Returns: Array of recently played songs
    func getRecentHistory(limit: Int = 50) async throws -> [Song] {
        return try await supabaseService.getRecentSongs(limit: limit)
    }
    
    /// Get listening history for a specific date range
    /// - Parameters:
    ///   - startDate: Start date of the range
    ///   - endDate: End date of the range
    /// - Returns: Array of songs played in the date range
    func getHistoryForDateRange(startDate: Date, endDate: Date) async throws -> [Song] {
        return try await supabaseService.getSongsInDateRange(startDate: startDate, endDate: endDate)
    }
    
    /// Get listening history for a specific artist
    /// - Parameter artist: Name of the artist
    /// - Returns: Array of songs by the artist
    func getHistoryForArtist(_ artist: String) async throws -> [Song] {
        return try await supabaseService.getSongsByArtist(artist)
    }
    
    /// Get listening history for a specific album
    /// - Parameter album: Name of the album
    /// - Returns: Array of songs from the album
    func getHistoryForAlbum(_ album: String) async throws -> [Song] {
        return try await supabaseService.getSongsByAlbum(album)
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
            let songExists = try await supabaseService.verifySongExists(song: song)
            if !songExists {
                try await supabaseService.storeSong(song)
                let verifiedAfterStore = try await supabaseService.verifySongExists(song: song)
                if !verifiedAfterStore {
                    return
                }
            }
            guard let user = try? await supabaseService.fetchCurrentUserProfileAsync() else { return }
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
            let exists = try await supabaseService.listeningHistoryExternalReferenceExists(externalReference: externalReference)
            if exists {
                return
            }
            // Check if this song was played very recently (within last 30 seconds)
            do {
                let recentPlays = try await supabaseService.getRecentPlaysForSong(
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
    let songExists = try await SupabaseService.shared.verifySongExists(song: song)
    if !songExists {
        try await SupabaseService.shared.storeSong(song)
    }
    
    // Create external reference for deduplication
    let externalReference: String
    if let appleMusicId = song.appleMusicId, !appleMusicId.isEmpty {
        externalReference = "apple_music:\(appleMusicId):\(playedAt.timeIntervalSince1970)"
    } else if let spotifyId = song.spotifyId, !spotifyId.isEmpty {
        externalReference = "spotify:\(spotifyId):\(playedAt.timeIntervalSince1970)"
    } else {
        // Fallback: create a hash-based reference
        let hashInput = "\(song.id.uuidString):\(song.album):\(song.artist):\(Int(playedAt.timeIntervalSince1970 / 60))"
        let hash = hashInput.data(using: .utf8)?.base64EncodedString() ?? hashInput
        externalReference = "hash:\(hash)"
    }
    
    // Check if this exact play already exists
    let exists = try await SupabaseService.shared.listeningHistoryExternalReferenceExists(externalReference: externalReference)
    if exists {
        return
    }
    
    // Check for recent plays of the same song to avoid duplicates from rapid refreshes
    do {
        let recentPlays = try await SupabaseService.shared.getRecentPlaysForSong(
            songId: song.id.uuidString,
            userId: await getCurrentUserId(),
            withinSeconds: 300 // 5 minutes
        )
        
        if !recentPlays.isEmpty {
            return
        }
    } catch {
        // Error checking recent plays, continuing with store
    }
    
    // Store the listening history entry
    let listeningHistory = ListeningHistory(
        id: UUID().uuidString,
        userId: await getCurrentUserId(),
        songId: song.id.uuidString,
        platformId: getPlatformId(for: song),
        timestamp: playedAt,
        durationSeconds: Int(song.duration),
        importedAt: Date(),
        source: "realtime",
        externalReference: externalReference,
        user: nil,
        song: nil,
        platform: nil
    )
    
    do {
        try await SupabaseService.shared.saveListeningHistory(listeningHistory)
    } catch {
        // Duplicate play detected, not a fatal error
        if (error as NSError).code == 23505 { // PostgreSQL unique constraint violation
            return
        }
        throw error
    }
}

private func getCurrentUserId() async -> String {
    // Implementation of getCurrentUserId function
    // This is a placeholder and should be replaced with the actual implementation
    return ""
}

private func getPlatformId(for song: Song) -> String {
    // Implementation of getPlatformId function
    // This is a placeholder and should be replaced with the actual implementation
    return ""
} 
