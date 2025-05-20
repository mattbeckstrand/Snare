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
    }
    
    // Sync both Spotify and Apple Music history
    func syncAllPlatforms() async throws {
        // Create async tasks for both platforms
        try await syncSpotifyHistory()
        try await syncAppleMusicHistory()
        
        // Notify that sync is complete
        NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
    }
    
    /// Sync Apple Music listening history
    func syncAppleMusicHistory() async throws {
        // Check Apple Music authorization before syncing
        let status = await MusicAuthorization.currentStatus
        if status != .authorized {
            let newStatus = await MusicAuthorization.request()
            if newStatus != .authorized {
                print("[syncAppleMusicHistory] Not authorized for Apple Music. Aborting sync.")
                throw AppleMusicError.notAuthorized
            }
        }
        // Get recently played items from Apple Music
        let fetchTimestamp = Date()
        let recentlyPlayed = try await appleMusicService.getRecentlyPlayed(limit: 30)
        for (index, song) in recentlyPlayed.enumerated() {
            print("[DEBUG] About to upsert song: \(song.title), id: \(song.id), appleMusicId: \(song.appleMusicId ?? "nil"), all fields: \(song)")
            print("[syncAppleMusicHistory] About to store song: \(song.title), id: \(song.id)")
            do {
                try await supabaseService.storeSong(song)
                print("[syncAppleMusicHistory] Song stored: \(song.title), id: \(song.id)")
            } catch {
                print("[syncAppleMusicHistory] Failed to store song: \(song.title), id: \(song.id), error: \(error)")
                continue // Skip storing listening history if song insert fails
            }
            print("[syncAppleMusicHistory] Now storing listening history for song id: \(song.id)")
            await storeRecentlyPlayed(song, source: "apple_music", positionInList: index, fetchTimestamp: fetchTimestamp)
        }
    }
    
    /// Sync Spotify listening history
    func syncSpotifyHistory() async throws {
        // Get recently played items from Spotify
        let recentlyPlayed = try await spotifyService.getRecentlyPlayed(limit: 100)
        for song in recentlyPlayed {
            try await supabaseService.storeSong(song)
            await storeRecentlyPlayed(song, source: "spotify")
        }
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
        print("[ListeningHistoryService] Storing recently played: \(song.title) from \(source)")
        do {
            // First verify the song exists in the songs table
            let songExists = try await supabaseService.verifySongExists(song: song)
            // If song doesn't exist, try to store it first
            if !songExists {
                print("[ListeningHistoryService] Song not found in database, storing it first...")
                try await supabaseService.storeSong(song)
                // Verify again after storing
                let verifiedAfterStore = try await supabaseService.verifySongExists(song: song)
                if !verifiedAfterStore {
                    print("[ListeningHistoryService] Failed to store song in database")
                    return
                }
            }
            guard let user = try? await supabaseService.fetchCurrentUserProfileAsync() else { return }
            // Set the correct platform_id based on the source
            let platformId: String
            if source == "apple_music" {
                platformId = appleMusicPlatformId
            } else if source == "spotify" {
                platformId = spotifyPlatformId
            } else {
                platformId = "unknown"
            }
            // --- DEDUPLICATION LOGIC ---
            let externalReference: String
            if source == "spotify", let playedAt = song.playedAt {
                externalReference = "spotify-\(user.id)-\(song.spotifyId ?? song.id.uuidString)-\(Int(playedAt.timeIntervalSince1970))"
            } else if source == "apple_music" {
                let fetchTime = fetchTimestamp ?? Date()
                let pos = positionInList ?? 0
                let fetchTimeInt = Int(fetchTime.timeIntervalSince1970)
                externalReference = "applemusic-\(user.id)-\(song.appleMusicId ?? song.id.uuidString)-\(fetchTimeInt)-\(pos)"
            } else {
                externalReference = "other-\(user.id)-\(song.id.uuidString)-\(ISO8601DateFormatter().string(from: Date()))"
            }
            let exists = try await supabaseService.listeningHistoryExternalReferenceExists(externalReference: externalReference)
            if exists {
                print("[ListeningHistoryService] Duplicate listening history found for external_reference: \(externalReference)")
                return
            }
            // Timestamp logic (same as before)
            let timestampToCheck: Date
            if source == "spotify", let playedAt = song.playedAt {
                timestampToCheck = playedAt
            } else if source == "apple_music" {
                if let playedAt = song.playedAt {
                    timestampToCheck = playedAt
                } else {
                    let now = Date()
                    let calendar = Calendar.current
                    timestampToCheck = calendar.date(bySetting: .second, value: 0, of: now) ?? now
                }
            } else {
                timestampToCheck = song.playedAt ?? Date()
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
            try await supabaseService.saveListeningHistory(history)
            print("[ListeningHistoryService] Successfully stored listening history for: \(song.title)")
        } catch {
            print("[ListeningHistoryService] Failed to store recently played song: \(error)")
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
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case durationMs = "duration_ms"
        case artists
        case album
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
}

struct SpotifyImageObject: Codable {
    let url: String
    let width: Int?
    let height: Int?
} 
