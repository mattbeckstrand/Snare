import Foundation

enum SpotifyError: Error {
    case notAuthorized
    case apiError(String)
    case decodingError
    case notAuthenticated
    case networkError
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
        
        var songs: [Song] = []
        for track in response.tracks.items {
            let song = await convertToAppSong(track)
            songs.append(song)
        }
        return songs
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
        request.timeoutInterval = 12
        
        let (data, urlResponse) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = urlResponse as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            if let jsonString = String(data: data, encoding: .utf8) {
    
            }
            throw SpotifyError.apiError("Failed to fetch recently played tracks.")
        }
        
        // Add detailed logging for the raw data
        if let jsonString = String(data: data, encoding: .utf8) {
    
        }
        
        let response = try JSONDecoder().decode(SpotifyRecentlyPlayedResponse.self, from: data)
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        
        var songs: [Song] = []
        for item in response.items {
            let playedAtDate = isoFormatter.date(from: item.playedAt)
            let song = await convertToAppSong(item.track, playedAt: playedAtDate)
            songs.append(song)
        }
        return songs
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
        
        var songs: [Song] = []
        for track in response.tracks {
            let song = await convertToAppSong(track)
            songs.append(song)
        }
        return songs
    }
    
    // MARK: - Search Stubs for ProfileViewModel
    func searchSongs(query: String, limit: Int = 25) async throws -> [Song] {
        let userToken = await authService.getAccessToken()
        let accessToken: String?
        if let token = userToken {
            accessToken = token
        } else {
            accessToken = await authService.getAppAccessToken()
        }
        guard let accessToken else {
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
        var songs: [Song] = []
        for track in response.tracks.items {
            let song = await convertToAppSong(track)
            songs.append(song)
        }
        return songs
    }

    func searchAlbums(query: String, limit: Int = 25) async throws -> [Album] {
        let userToken = await authService.getAccessToken()
        let accessToken: String?
        if let token = userToken {
            accessToken = token
        } else {
            accessToken = await authService.getAppAccessToken()
        }
        guard let accessToken else {
            throw SpotifyError.notAuthorized
        }
        var components = URLComponents(string: "https://api.spotify.com/v1/search")!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "type", value: "album"),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        guard let url = components.url else {
            throw SpotifyError.apiError("Invalid URL")
        }
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(SpotifyAlbumSearchResponse.self, from: data)
        var albums: [Album] = []
        for album in response.albums.items {
            let albumResult = await convertToAppAlbum(album)
            albums.append(albumResult)
        }
        return albums
    }

    func searchArtists(query: String, limit: Int = 25) async throws -> [SpotifyArtistSearchItem] {
        let userToken = await authService.getAccessToken()
        let accessToken: String?
        if let token = userToken {
            accessToken = token
        } else {
            accessToken = await authService.getAppAccessToken()
        }
        guard let accessToken else {
            throw SpotifyError.notAuthorized
        }
        var components = URLComponents(string: "https://api.spotify.com/v1/search")!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "type", value: "artist"),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        guard let url = components.url else {
            throw SpotifyError.apiError("Invalid URL")
        }
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(SpotifyArtistSearchResponse.self, from: data)
        return response.artists.items
    }
    
    // MARK: - Playback
    /// Start playing a song (stub for now)
    func playSong(_ song: Song) async throws {
        // TODO: Implement actual Spotify playback logic
        // For now, just store as recently played
        await ListeningHistoryService.shared.storeRecentlyPlayed(song, source: "spotify")
    }
    
    // MARK: - Track Operations
    
    /// Get a single track by Spotify ID
    func getTrack(id: String) async throws -> SpotifyTrackObject {
        guard let token = await authService.getAccessToken() else {
            throw SpotifyError.notAuthenticated
        }
        
        let url = URL(string: "https://api.spotify.com/v1/tracks/\(id)")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SpotifyError.networkError
        }
        
        guard httpResponse.statusCode == 200 else {
            throw SpotifyError.apiError("HTTP \(httpResponse.statusCode)")
        }
        
        let track = try JSONDecoder().decode(SpotifyTrackObject.self, from: data)
        return track
    }
    
    // MARK: - Helpers
    
    private func convertToAppSong(_ track: SpotifyTrackObject, playedAt: Date? = nil) async -> Song {
        // UUIDv5 URL namespace: 6ba7b811-9dad-11d1-80b4-00c04fd430c8
        let urlNamespace = UUID(uuidString: "6ba7b811-9dad-11d1-80b4-00c04fd430c8")!
        let stableId = UUIDv5.namespaceUUID(namespace: urlNamespace, name: "spotify:\(track.id)")
        
        let title = track.name
        let artist = track.artists.first?.name ?? ""
        let album = track.album.name
        
        // Prioritize Spotify's native artwork (fast), fallback to MusicBrainz only if needed
        let albumArtUrl = await getSpotifyArtworkUrl(from: track.album, artist: artist, album: album)
        
        let duration = Double(track.durationMs) / 1000.0
        let genre = track.album.genres?.first ?? ""
        let releaseDate: Date? = {
            let formatter = ISO8601DateFormatter()
            if let dateString = track.album.releaseDate {
                // Handle both yyyy-MM-dd and yyyy formats
                if dateString.count == 10 {
                    formatter.formatOptions = [.withFullDate]
                } else if dateString.count == 4 {
                    return formatter.date(from: "\(dateString)-01-01T00:00:00Z")
                }
                return formatter.date(from: dateString)
            }
            return nil
        }()
        let createdAt = Date()
        
        // Extract ISRC from external_ids if available
        let isrc = track.external_ids?["isrc"]
        
        // Debug logging for ISRC
        print("🔍 [SpotifyService] Converting track: \(title) by \(artist)")
        print("🔍 [SpotifyService] Track external_ids: \(track.external_ids ?? [:])")
        print("🔍 [SpotifyService] Extracted ISRC: \(isrc ?? "nil")")
        
        return Song(
            id: stableId,
            title: title,
            artist: artist,
            album: album,
            albumArtUrl: albumArtUrl,
            duration: duration,
            genre: genre,
            releaseDate: releaseDate,
            createdAt: createdAt,
            spotifyId: track.id,
            appleMusicId: nil,
            previewUrl: track.previewUrl,
            externalUrls: track.externalUrls,
            playedAt: playedAt,
            isrc: isrc
        )
    }

    private func convertToAppAlbum(_ album: SpotifyAlbumObject) async -> Album {
        let releaseDate: Date? = {
            let formatter = ISO8601DateFormatter()
            if let dateString = album.releaseDate {
                // Handle both yyyy-MM-dd and yyyy formats
                if dateString.count == 10 {
                    formatter.formatOptions = [.withFullDate]
                } else if dateString.count == 4 {
                    return formatter.date(from: "\(dateString)-01-01T00:00:00Z")
                }
                return formatter.date(from: dateString)
            }
            return nil
        }()
        
        // Extract artist names from the artists array
        let artistNames = album.artists?.map { $0.name } ?? []
        let artistString = artistNames.joined(separator: ", ")
        
        // Prioritize Spotify's native artwork (fast), fallback to MusicBrainz only if needed
        let artworkUrl = await getSpotifyArtworkUrl(from: album, artist: artistString, album: album.name)
        
        return Album(
            id: UUID(),
            title: album.name,
            artist: artistString,
            artworkUrl: artworkUrl,
            releaseDate: releaseDate,
            totalTracks: nil,
            genres: album.genres,
            createdAt: Date(),
            appleMusicId: nil,
            spotifyId: album.id,
            previewUrl: nil,
            externalUrls: ["spotify": "https://open.spotify.com/album/\(album.id)"]
        )
    }
    
    /// Get artwork URL prioritizing Spotify native artwork with MusicBrainz fallback
    private func getSpotifyArtworkUrl(from album: SpotifyAlbumObject, artist: String, album albumName: String) async -> String {
        // Try Spotify's native artwork first (fastest)
        if !album.images.isEmpty {
            // Get the best quality image available
            let bestImage = album.images.max { $0.width ?? 0 < $1.width ?? 0 }
            if let artworkUrl = bestImage?.url, !artworkUrl.isEmpty {
                print("✅ Using Spotify native artwork for: \(albumName)")
                return artworkUrl
            }
        }
        print("⚠️ No Spotify artwork for: \(albumName), returning empty string.")
        // Fallback: return empty string if no artwork found
        return ""
    }
    
    private func date(from string: String) -> Date? {
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = isoFormatter.date(from: string) {
            return date
        }
        
        // Fallback for yyyy-MM-dd
        isoFormatter.formatOptions = [.withFullDate]
        if let date = isoFormatter.date(from: string) {
            return date
        }
        
        // Fallback for yyyy
        if let year = Int(string), string.count == 4 {
            var components = DateComponents()
            components.year = year
            return Calendar.current.date(from: components)
        }
        
        return nil
    }
    
    /// Get album art URL with multiple fallback sources
    nonisolated private static func getAlbumArtUrl(primaryUrl: String?, artist: String, album: String, title: String) -> String {
        // Return primary URL if available and valid
        if let primaryUrl = primaryUrl, !primaryUrl.isEmpty {
            return primaryUrl
        }
        
        // Create a local SVG placeholder instead of relying on external services
        let displayText = album.isEmpty ? (title.isEmpty ? "♪" : String(title.prefix(2)).uppercased()) : String(album.prefix(2)).uppercased()
        
        // Generate a consistent color based on content
        let colors = ["4f46e5", "7c3aed", "db2777", "dc2626", "ea580c", "059669", "0891b2", "1d4ed8"]
        let content = "\(artist)\(album)\(title)"
        let colorIndex = abs(content.hashValue) % colors.count
        let bgColor = colors[colorIndex]
        
        // Create a simple SVG data URL (more reliable than external services)
        let svgString = """
        <svg width="300" height="300" xmlns="http://www.w3.org/2000/svg">
            <rect width="300" height="300" fill="#\(bgColor)"/>
            <text x="150" y="170" font-family="Arial, sans-serif" font-size="48" font-weight="bold" 
                  text-anchor="middle" fill="white">\(displayText)</text>
        </svg>
        """
        
        if let svgData = svgString.data(using: .utf8) {
            let base64 = svgData.base64EncodedString()
            return "data:image/svg+xml;base64,\(base64)"
        }
        
        // Ultimate fallback - empty string will show system placeholder
        return ""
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

    struct SpotifyAlbumSearchResponse: Codable {
        let albums: SpotifyPagingObject<SpotifyAlbumObject>
    }

    struct SpotifyArtistSearchItem: Codable {
        let id: String
        let name: String
        let images: [SpotifyImageObject]
    }

    struct SpotifyArtistSearchResponse: Codable {
        let artists: SpotifyPagingObject<SpotifyArtistSearchItem>
    }

    // Fetch the first image URL for an artist by name
    func fetchArtistImageUrl(artistName: String) async -> String? {
        do {
            let results = try await searchArtists(query: artistName)
            if let artistObj = results.first, let imageUrl = artistObj.images.first?.url {
                return imageUrl
            }
        } catch {
            print("Error fetching artist image: \(error)")
        }
        return nil
    }
} 