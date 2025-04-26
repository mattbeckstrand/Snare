import Foundation
import Combine
import MusicKit

// Add notification name extension
extension Notification.Name {
    static let listeningHistorySynced = Notification.Name("listeningHistorySynced")
}

class ListeningHistoryService {
    static let shared = ListeningHistoryService()
    
    private let supabaseService = SupabaseService.shared
    private let spotifyService = SpotifyAuthService.shared
    private let dateFormatter = ISO8601DateFormatter()
    
    private init() {
        dateFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }
    
    // Sync both Spotify and Apple Music history
    func syncAllPlatforms() async throws {
        async let spotifySync = syncSpotifyHistory()
        async let appleMusicSync = syncAppleMusicHistory()
        try await (spotifySync, appleMusicSync)
    }
    
    // Sync Spotify listening history
    func syncSpotifyHistory() async throws {
        guard let (accessToken, _) = spotifyService.getTokens() else {
            throw NSError(domain: "ListeningHistoryService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated with Spotify"])
        }
        
        let url = URL(string: "https://api.spotify.com/v1/me/player/recently-played?limit=50")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(SpotifyRecentlyPlayedResponse.self, from: data)
        
        let entries = response.items.map { item -> ListeningHistoryEntry in
            let track = item.track
            return ListeningHistoryEntry(
                id: UUID().uuidString,
                userID: supabaseService.getCurrentSession()?.user.id ?? "",
                songID: track.id,
                platformID: "spotify",
                timestamp: dateFormatter.date(from: item.playedAt) ?? Date(),
                durationSeconds: track.durationMs / 1000,
                source: .imported,
                externalReference: track.id,
                user: nil,
                song: Song(
                    id: track.id,
                    title: track.name,
                    artist: track.artists.first?.name ?? "Unknown Artist",
                    album: track.album.name,
                    albumArtUrl: track.album.images.first?.url ?? "",
                    duration: Double(track.durationMs) / 1000.0,
                    genre: "",
                    releaseDate: Date(),
                    appleMusicID: nil,
                    spotifyID: track.id
                ),
                platform: .spotify
            )
        }
        
        // Store entries one by one
        for entry in entries {
            try await supabaseService.trackListening(entry: entry)
        }
        
        // Notify that sync is complete
        NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
    }
    
    // Sync Apple Music listening history
    func syncAppleMusicHistory() async throws {
        let status = try await MusicAuthorization.request()
        guard status == .authorized else {
            throw NSError(domain: "ListeningHistoryService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authorized for Apple Music"])
        }
        
        // Get recently played items
        var request = MusicRecentlyPlayedRequest<MusicKit.Song>()
        request.limit = 50
        
        let response = try await request.response()
        let entries = try response.items.compactMap { track -> ListeningHistoryEntry? in
            let song = Song(
                id: track.id.rawValue,
                title: track.title,
                artist: track.artistName,
                album: track.albumTitle ?? "",
                albumArtUrl: track.artwork?.url(width: 300, height: 300)?.absoluteString ?? "",
                duration: track.duration ?? 0,
                genre: track.genreNames.first ?? "",
                releaseDate: track.releaseDate ?? Date(),
                appleMusicID: track.id.rawValue,
                spotifyID: nil
            )
            
            return ListeningHistoryEntry(
                id: UUID().uuidString,
                userID: supabaseService.getCurrentSession()?.user.id ?? "",
                songID: song.id,
                platformID: "apple_music",
                timestamp: Date(), // Apple Music doesn't provide exact play time in this case
                durationSeconds: Int(track.duration ?? 0),
                source: .imported,
                externalReference: track.id.rawValue,
                user: nil,
                song: song,
                platform: .appleMusic
            )
        }
        
        // Store entries one by one
        for entry in entries {
            try await supabaseService.trackListening(entry: entry)
        }
        
        // Notify that sync is complete
        NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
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
