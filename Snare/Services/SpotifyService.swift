import Foundation

enum SpotifyError: Error {
    case notAuthorized
    case apiError(String)
    case decodingError
}

@MainActor
final class SpotifyService {
    static let shared = SpotifyService()
    private let authService = SpotifyAuthService.shared
    
    private init() {}
    
    // MARK: - Search
    
    /// Search for songs, albums, and artists
    /// - Parameters:
    ///   - query: The search term
    ///   - limit: Maximum number of results (default: 25)
    /// - Returns: Search results containing songs, albums, and artists
    func search(query: String, limit: Int = 25) async throws -> [Song] {
        guard let accessToken = await authService.getAccessToken() else {
            throw SpotifyError.notAuthorized
        }
        
        var components = URLComponents(string: "https://api.spotify.com/v1/search")!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "type", value: "track"),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        
        guard let url = components.url else {
            throw SpotifyError.apiError("Invalid URL")
        }
        
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(SpotifySearchResponse.self, from: data)
        
        return response.tracks.items.map { track in
            convertToAppSong(track)
        }
    }
    
    // MARK: - Recently Played
    
    /// Get the user's recently played tracks
    /// - Parameter limit: Maximum number of tracks to return
    /// - Returns: Array of recently played songs
    func getRecentlyPlayed(limit: Int = 50) async throws -> [Song] {
        guard let accessToken = await authService.getAccessToken() else {
            throw SpotifyError.notAuthorized
        }
        
        var components = URLComponents(string: "https://api.spotify.com/v1/me/player/recently-played")!
        components.queryItems = [
            URLQueryItem(name: "limit", value: String(limit))
        ]
        
        guard let url = components.url else {
            throw SpotifyError.apiError("Invalid URL")
        }
        
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(SpotifyRecentlyPlayedResponse.self, from: data)
        
        return response.items.map { item in
            convertToAppSong(item.track)
        }
    }
    
    // MARK: - Recommendations
    
    /// Get personalized track recommendations
    /// - Returns: Array of recommended songs
    func getRecommendations() async throws -> [Song] {
        guard let accessToken = await authService.getAccessToken() else {
            throw SpotifyError.notAuthorized
        }
        
        // First, get the user's top tracks to use as seed tracks
        let topTracksUrl = URL(string: "https://api.spotify.com/v1/me/top/tracks?limit=5&time_range=short_term")!
        var topTracksRequest = URLRequest(url: topTracksUrl)
        topTracksRequest.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (topTracksData, _) = try await URLSession.shared.data(for: topTracksRequest)
        let topTracksResponse = try JSONDecoder().decode(SpotifyPagingObject<SpotifyTrackObject>.self, from: topTracksData)
        
        let seedTracks = topTracksResponse.items.prefix(5).map { $0.id }.joined(separator: ",")
        
        // Get recommendations based on top tracks
        var components = URLComponents(string: "https://api.spotify.com/v1/recommendations")!
        components.queryItems = [
            URLQueryItem(name: "seed_tracks", value: seedTracks),
            URLQueryItem(name: "limit", value: "20")
        ]
        
        guard let url = components.url else {
            throw SpotifyError.apiError("Invalid URL")
        }
        
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(SpotifyRecommendationsResponse.self, from: data)
        
        return response.tracks.map { track in
            convertToAppSong(track)
        }
    }
    
    // MARK: - Helpers
    
    private func convertToAppSong(_ track: SpotifyTrackObject) -> Song {
        return Song(
            id: UUID(),
            title: track.name,
            artist: track.artists.first?.name ?? "",
            album: track.album.name,
            albumArtUrl: track.album.images.first?.url ?? "",
            duration: Double(track.durationMs) / 1000.0,
            genre: nil, // Spotify doesn't provide genre in track object
            releaseDate: nil, // Not available from track object
            createdAt: Date(),
            spotifyId: track.id,
            appleMusicId: nil,
            previewUrl: nil,
            externalUrls: nil
        )
    }
    
    // MARK: - Response Types
    
    struct SpotifySearchResponse: Codable {
        let tracks: SpotifyPagingObject<SpotifyTrackObject>
    }
    
    struct SpotifyPagingObject<T: Codable>: Codable {
        let items: [T]
        let total: Int
        let limit: Int
        let offset: Int
    }
    
    struct SpotifyRecommendationsResponse: Codable {
        let tracks: [SpotifyTrackObject]
    }
} 