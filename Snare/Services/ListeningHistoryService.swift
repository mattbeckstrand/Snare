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
        // Get recently played items from Apple Music
        let recentlyPlayed = try await appleMusicService.getRecentlyPlayed(limit: 100)
        
        // Convert to our app's models and store in Supabase
        for song in recentlyPlayed {
            try await supabaseService.storeSong(song)
        }
    }
    
    /// Sync Spotify listening history
    func syncSpotifyHistory() async throws {
        // Get recently played items from Spotify
        let recentlyPlayed = try await spotifyService.getRecentlyPlayed(limit: 100)
        
        // Convert to our app's models and store in Supabase
        for song in recentlyPlayed {
            try await supabaseService.storeSong(song)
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
    
    // Store a song as recently played
    func storeRecentlyPlayed(_ song: Song, source: ListeningSource = .appleMusic) async {
        do {
            guard let user = try? await supabaseService.fetchCurrentUserProfileAsync() else { return }
            let history = ListeningHistory(
                id: UUID().uuidString,
                userId: user.id,
                songId: song.id.uuidString,
                platformId: nil, // Optionally set if you have platform info
                timestamp: Date(),
                durationSeconds: Int(song.duration),
                source: source,
                externalReference: nil,
                user: nil,
                song: nil,
                platform: nil
            )
            try await supabaseService.saveListeningHistory(history)
        } catch {
            print("Failed to store recently played song: \(error)")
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
