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
    /// Start playing a song on the user's active Spotify device using the Web API
    /// - Parameter song: The `Song` to play. Must contain a valid `spotifyId`.
    func playSong(_ song: Song) async throws {
        // Ensure we have a Spotify track ID
        guard let trackId = song.spotifyId, !trackId.isEmpty else {
            throw SpotifyError.apiError("No Spotify ID available for this song")
        }

        // An authenticated user access token with `user-modify-playback-state` is required
        guard let accessToken = await authService.getAccessToken() else {
            throw SpotifyError.notAuthorized
        }

        // Build the request to start playback
        let url = URL(string: "https://api.spotify.com/v1/me/player/play")!
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")

        // Body: play this single track URI
        let body: [String: Any] = [
            "uris": ["spotify:track:\(trackId)"]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        // Perform the request
        let (_, response) = try await URLSession.shared.data(for: request)

        // Validate HTTP response
        if let httpResponse = response as? HTTPURLResponse, !(200...299).contains(httpResponse.statusCode) {
            throw SpotifyError.apiError("HTTP \(httpResponse.statusCode)")
        }

        // Record in recently played for local history purposes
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
        let artistNamesArr = track.artists.map { $0.name }
        let artistIDsArr = track.artists.map { $0.id }
        let artist = artistNamesArr.first ?? ""
        let album = track.album.name
        
        #if DEBUG
        print("🎵 [SpotifyDebug] Converting track '\(title)' - Raw artists from API: \(artistNamesArr) - Using primary artist: '\(artist)'")
        #endif
        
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
            isrc: isrc,
            artistIDs: artistIDsArr,
            artistNames: artistNamesArr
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
    
    /// Get artwork URL prioritizing Spotify native artwork with iTunes fallback
    private func getSpotifyArtworkUrl(from album: SpotifyAlbumObject, artist: String, album albumName: String) async -> String {
        // Try Spotify's native artwork first (fastest)
        if !album.images.isEmpty {
            // Get the best quality image available
            let bestImage = album.images.max { $0.width ?? 0 < $1.width ?? 0 }
            if let artworkUrl = bestImage?.url, !artworkUrl.isEmpty {
                return artworkUrl
            }
        }
        
        // Fallback to iTunes search when Spotify doesn't have artwork
        if !artist.isEmpty && !albumName.isEmpty {
            let searchTerm = "\(artist) \(albumName)"
            let itunesUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !itunesUrl.isEmpty {
                return itunesUrl
            }
        }
        
        // Try with just artist name
        if !artist.isEmpty {
            let itunesUrl = await ItunesArtworkService.shared.lookup(term: artist, entity: "album")
            if !itunesUrl.isEmpty {
                return itunesUrl
            }
        }
        
        // Try with just album name
        if !albumName.isEmpty {
            let itunesUrl = await ItunesArtworkService.shared.lookup(term: albumName, entity: "album")
            if !itunesUrl.isEmpty {
                return itunesUrl
            }
        }
        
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
        }
        return nil
    }
    
    // MARK: - New Releases
    
    func fetchNewReleases(limit: Int = 20, offset: Int = 0) async throws -> [Album] {
        print("🎵 Spotify: Starting fetchNewReleases...")
        // Use client credentials flow for public data (no user auth required)
        let accessToken: String
        do {
            accessToken = try await getClientCredentialsToken()
            print("✅ Spotify: Got client credentials token")
        } catch {
            print("❌ Spotify: Failed to get client credentials token: \(error)")
            return []
        }
        
        // Try to get more recent releases by using a larger limit and filtering by date
        let fetchLimit = min(50, limit * 3) // Fetch more to filter for recent ones
        let url = "https://api.spotify.com/v1/browse/new-releases?limit=\(fetchLimit)&offset=\(offset)"
        
        var request = URLRequest(url: URL(string: url)!)
        request.httpMethod = "GET"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        print("🌐 Spotify: Making request to \(url)")
        let (data, _) = try await URLSession.shared.data(for: request)
        
        print("📦 Spotify: Got response data (\(data.count) bytes)")
        
        struct NewReleasesResponse: Codable {
            let albums: AlbumsContainer
        }
        
        struct AlbumsContainer: Codable {
            let items: [SpotifyAlbum]
        }
        
        struct SpotifyAlbum: Codable {
            let id: String
            let name: String
            let artists: [SpotifyArtist]
            let images: [SpotifyImage]
            let release_date: String
            let total_tracks: Int
        }
        
        struct SpotifyArtist: Codable {
            let name: String
        }
        
        struct SpotifyImage: Codable {
            let url: String
            let height: Int?
            let width: Int?
        }
        
        let response = try JSONDecoder().decode(NewReleasesResponse.self, from: data)
        
        print("🎵 Spotify: Decoded \(response.albums.items.count) albums")
        
        // Filter and prioritize recent releases
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        
        let albums = response.albums.items.compactMap { album -> (Album, Int)? in
            let releaseDate = dateFormatter.date(from: album.release_date)
            let daysSinceRelease = releaseDate.map { Calendar.current.dateComponents([.day], from: $0, to: Date()).day ?? 0 } ?? 999
            
            // Skip albums older than 6 months (180 days) unless we don't have enough recent ones
            let albumObj = Album(
                id: UUID(),
                title: album.name,
                artist: album.artists.first?.name ?? "Unknown Artist",
                artworkUrl: album.images.first?.url ?? "",
                releaseDate: releaseDate,
                totalTracks: album.total_tracks,
                genres: nil,
                createdAt: Date(),
                appleMusicId: nil,
                spotifyId: album.id,
                previewUrl: nil,
                externalUrls: nil
            )
            
            print("🎵 Album '\(album.name)' by \(album.artists.first?.name ?? "Unknown") - released \(album.release_date) (\(daysSinceRelease) days ago)")
            return (albumObj, daysSinceRelease)
        }
        
        // Sort by release date (most recent first) and take the requested limit
        let sortedAlbums = albums.sorted { $0.1 < $1.1 } // Sort by days since release (ascending = most recent first)
        let recentAlbums = Array(sortedAlbums.prefix(limit)).map { $0.0 }
        
        print("🎵 Spotify: Returning \(recentAlbums.count) albums, most recent from \(sortedAlbums.first?.1 ?? 999) days ago")
        return recentAlbums
    }
    
    // MARK: - Popular Albums
    
    func fetchPopularAlbums(limit: Int = 20, offset: Int = 0) async throws -> [Album] {
        print("🔥 Spotify: Starting fetchPopularAlbums...")
        let accessToken = try await getClientCredentialsToken()
        print("✅ Spotify: Got client credentials token for popular albums")
        
        // Get featured playlists first
        let playlistsUrl = "https://api.spotify.com/v1/browse/featured-playlists?limit=10"
        
        var playlistRequest = URLRequest(url: URL(string: playlistsUrl)!)
        playlistRequest.httpMethod = "GET"
        playlistRequest.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        print("🌐 Spotify: Getting featured playlists...")
        let (playlistData, _) = try await URLSession.shared.data(for: playlistRequest)
        
        struct FeaturedPlaylistsResponse: Codable {
            let playlists: PlaylistsContainer
        }
        
        struct PlaylistsContainer: Codable {
            let items: [SpotifyPlaylist]
        }
        
        struct SpotifyPlaylist: Codable {
            let id: String
            let name: String
        }
        
        let playlistResponse = try JSONDecoder().decode(FeaturedPlaylistsResponse.self, from: playlistData)
        print("🎵 Spotify: Found \(playlistResponse.playlists.items.count) featured playlists")
        
        var allAlbums: [Album] = []
        
        // Get tracks from the first few playlists
        for playlist in playlistResponse.playlists.items.prefix(3) {
            let tracksUrl = "https://api.spotify.com/v1/playlists/\(playlist.id)/tracks?limit=50"
            
            var tracksRequest = URLRequest(url: URL(string: tracksUrl)!)
            tracksRequest.httpMethod = "GET"
            tracksRequest.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            
            do {
                let (tracksData, _) = try await URLSession.shared.data(for: tracksRequest)
                
                struct PlaylistTracksResponse: Codable {
                    let items: [PlaylistTrackItem]
                }
                
                struct PlaylistTrackItem: Codable {
                    let track: SpotifyTrack?
                }
                
                struct SpotifyTrack: Codable {
                    let album: SpotifyAlbum
                }
                
                struct SpotifyAlbum: Codable {
                    let id: String
                    let name: String
                    let artists: [SpotifyArtist]
                    let images: [SpotifyImage]
                    let release_date: String
                    let total_tracks: Int
                }
                
                struct SpotifyArtist: Codable {
                    let name: String
                }
                
                struct SpotifyImage: Codable {
                    let url: String
                    let height: Int?
                    let width: Int?
                }
                
                let tracksResponse = try JSONDecoder().decode(PlaylistTracksResponse.self, from: tracksData)
                
                // Extract unique albums from tracks
                let albumsFromPlaylist = tracksResponse.items.compactMap { item -> Album? in
                    guard let track = item.track else { return nil }
                    
                    let dateFormatter = DateFormatter()
                    dateFormatter.dateFormat = "yyyy-MM-dd"
                    let releaseDate = dateFormatter.date(from: track.album.release_date)
                    
                    return Album(
                        id: UUID(),
                        title: track.album.name,
                        artist: track.album.artists.first?.name ?? "Unknown Artist",
                        artworkUrl: track.album.images.first?.url ?? "",
                        releaseDate: releaseDate,
                        totalTracks: track.album.total_tracks,
                        genres: nil,
                        createdAt: Date(),
                        appleMusicId: nil,
                        spotifyId: track.album.id,
                        previewUrl: nil,
                        externalUrls: nil
                    )
                }
                
                allAlbums.append(contentsOf: albumsFromPlaylist)
                print("🎵 Added \(albumsFromPlaylist.count) albums from playlist '\(playlist.name)'")
                
            } catch {
                print("❌ Error getting tracks for playlist \(playlist.name): \(error)")
            }
        }
        
        // Remove duplicates based on Spotify ID and limit results
        let deduped = Set(allAlbums.map { $0.spotifyId }).compactMap { id in
            allAlbums.first { $0.spotifyId == id }
        }
        let sliced = Array(deduped.dropFirst(offset).prefix(limit))
        let uniqueAlbums = sliced
        
        print("🔥 Spotify: Returning \(uniqueAlbums.count) popular albums")
        return uniqueAlbums
    }
    
    // MARK: - Client Credentials Flow
    
    private func getClientCredentialsToken() async throws -> String {
        let url = URL(string: "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/spotify-token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        // Supabase edge function requires apikey & Authorization headers
        let anonKey = AppConfig.shared.supabaseAnonKey
        request.addValue(anonKey, forHTTPHeaderField: "apikey")
        request.addValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
        // Edge function expects JSON body with grant_type
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = #"{"grant_type":"client_credentials"}"#.data(using: .utf8)
        #if DEBUG
        if let bodyData = request.httpBody,
           let bodyStr = String(data: bodyData, encoding: .utf8) {
            let ct = request.value(forHTTPHeaderField: "Content-Type") ?? "nil"
            print("🎧 [SpotifyService] client-cred CT=\(ct) body=\(bodyStr)")
        }
        #endif
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            let bodyPreview = String(data: data, encoding: .utf8) ?? "<non-utf8 body>"
            print("❌ Spotify token edge fn failed: status=\(http.statusCode) body=\(bodyPreview)")
            throw SpotifyError.notAuthorized
        }
        struct Response: Decodable { let access_token: String }
        return try JSONDecoder().decode(Response.self, from: data).access_token
    }
    
    // MARK: - Playlists
    
    /// Get the user's playlists
    /// - Returns: Array of user's playlists
    func getUserPlaylists() async throws -> [Playlist] {
        guard let accessToken = await authService.getAccessToken() else {
            throw SpotifyError.notAuthorized
        }
        
        var components = URLComponents(string: "https://api.spotify.com/v1/me/playlists")!
        components.queryItems = [
            URLQueryItem(name: "limit", value: "50")
        ]
        
        guard let url = components.url else {
            throw SpotifyError.apiError("Invalid URL")
        }
        
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(SpotifyPlaylistResponse.self, from: data)
        
        return response.items.map { playlist in
            Playlist(
                id: playlist.id,
                name: playlist.name,
                description: playlist.description,
                artworkUrl: playlist.images.first?.url,
                owner: playlist.owner.display_name,
                platform: "spotify",
                platformId: playlist.id,
                trackCount: playlist.tracks.total,
                isPublic: playlist.isPublic,
                createdAt: nil,
                updatedAt: nil
            )
        }
    }
    
    /// Get tracks from a specific playlist
    /// - Parameter playlistId: The Spotify playlist ID
    /// - Returns: Array of songs in the playlist
    func getPlaylistTracks(playlistId: String) async throws -> [Song] {
        guard let accessToken = await authService.getAccessToken() else {
            throw SpotifyError.notAuthorized
        }
        
        var components = URLComponents(string: "https://api.spotify.com/v1/playlists/\(playlistId)/tracks")!
        components.queryItems = [
            URLQueryItem(name: "limit", value: "100")
        ]
        
        guard let url = components.url else {
            throw SpotifyError.apiError("Invalid URL")
        }
        
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        
        struct PlaylistTracksResponse: Codable {
            let items: [PlaylistTrackItem]
        }
        
        struct PlaylistTrackItem: Codable {
            let track: SpotifyTrackObject?
        }
        
        let response = try JSONDecoder().decode(PlaylistTracksResponse.self, from: data)
        
        var songs: [Song] = []
        for item in response.items {
            if let track = item.track {
                let song = await convertToAppSong(track)
                songs.append(song)
            }
        }
        
        return songs
    }
    
    /// Get tracks from a public playlist without requiring user authentication
    /// - Parameter playlistId: The Spotify playlist ID
    /// - Returns: Array of songs in the playlist
    func getPublicPlaylistTracks(playlistId: String) async throws -> [Song] {
        // Use client credentials flow for public playlist access
        let accessToken = try await getClientCredentialsToken()
        
        var components = URLComponents(string: "https://api.spotify.com/v1/playlists/\(playlistId)/tracks")!
        components.queryItems = [
            URLQueryItem(name: "limit", value: "100")
        ]
        
        guard let url = components.url else {
            throw SpotifyError.apiError("Invalid URL")
        }
        
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        // Check if the playlist is public
        if let httpResponse = response as? HTTPURLResponse {
            if httpResponse.statusCode == 403 {
                throw SpotifyError.apiError("This playlist is private and cannot be accessed.")
            } else if httpResponse.statusCode == 404 {
                throw SpotifyError.apiError("Playlist not found.")
            }
        }
        
        struct PlaylistTracksResponse: Codable {
            let items: [PlaylistTrackItem]
        }
        
        struct PlaylistTrackItem: Codable {
            let track: SpotifyTrackObject?
        }
        
        let playlistResponse = try JSONDecoder().decode(PlaylistTracksResponse.self, from: data)
        
        var songs: [Song] = []
        for item in playlistResponse.items {
            if let track = item.track {
                let song = await convertToAppSong(track)
                songs.append(song)
            }
        }
        
        return songs
    }

    /// Creates a new playlist and adds tracks to it.
    /// - Parameters:
    ///   - name: The name of the new playlist.
    ///   - description: An optional description for the playlist.
    ///   - tracks: An array of `Song` objects to add to the playlist.
    func addPlaylistToLibrary(name: String, description: String?, tracks: [Song]) async throws {
        guard let accessToken = await authService.getAccessToken(),
              let userId = await authService.getUserId() else {
            print("[SpotifyService] addPlaylistToLibrary: Not authorized – missing user access token or userId")
            throw SpotifyError.notAuthorized
        }

        print("[SpotifyService] addPlaylistToLibrary → Creating playlist '\(name)' for userId=\(userId). trackCount=\(tracks.count)")

        // 1. Create a new playlist
        let createPlaylistUrl = URL(string: "https://api.spotify.com/v1/users/\(userId)/playlists")!
        var createRequest = URLRequest(url: createPlaylistUrl)
        createRequest.httpMethod = "POST"
        createRequest.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        createRequest.addValue("application/json", forHTTPHeaderField: "Content-Type")

        let createBody: [String: Any] = [
            "name": name,
            "public": false,
            "description": description ?? "Created by Snare"
        ]
        createRequest.httpBody = try JSONSerialization.data(withJSONObject: createBody)

        let (createData, createResponse) = try await URLSession.shared.data(for: createRequest)
        print("[SpotifyService] create playlist response status: \((createResponse as? HTTPURLResponse)?.statusCode ?? 0)")
        
        guard let httpCreateResponse = createResponse as? HTTPURLResponse, httpCreateResponse.statusCode == 201 else {
            if let body = String(data: createData, encoding: .utf8) {
                print("[SpotifyService] create playlist error body: \(body)")
            }
            let statusCode = (createResponse as? HTTPURLResponse)?.statusCode ?? 0
            throw SpotifyError.apiError("Failed to create playlist. Status: \(statusCode)")
        }

        let createdPlaylist = try JSONDecoder().decode(SpotifyPlaylistObject.self, from: createData)
        let newPlaylistId = createdPlaylist.id
        print("[SpotifyService] Playlist created – id=\(newPlaylistId)")

        // 2. Find Spotify URIs for the tracks
        print("[SpotifyService] Resolving Spotify track URIs…")
        var trackUris: [String] = []
        for track in tracks {
            if let spotifyId = track.spotifyId {
                trackUris.append("spotify:track:\(spotifyId)")
            } else {
                // If no Spotify ID, search for the track
                let searchResults = try await searchSongs(query: "\(track.title) \(track.artist)", limit: 1)
                if let firstResult = searchResults.first, let foundId = firstResult.spotifyId {
                    trackUris.append("spotify:track:\(foundId)")
                }
            }
        }

        // 3. Add tracks to the new playlist
        print("[SpotifyService] Resolved \(trackUris.count) URIs, adding to playlist…")

        let addTracksUrl = URL(string: "https://api.spotify.com/v1/playlists/\(newPlaylistId)/tracks")!
        var addRequest = URLRequest(url: addTracksUrl)
        addRequest.httpMethod = "POST"
        addRequest.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        addRequest.addValue("application/json", forHTTPHeaderField: "Content-Type")

        let addBody: [String: Any] = ["uris": trackUris]
        addRequest.httpBody = try JSONSerialization.data(withJSONObject: addBody)

        let (addData, addResponse) = try await URLSession.shared.data(for: addRequest)
        print("[SpotifyService] add tracks response status: \((addResponse as? HTTPURLResponse)?.statusCode ?? 0)")

        guard let httpAddResponse = addResponse as? HTTPURLResponse, httpAddResponse.statusCode == 201 else {
            if let reqBody = String(data: addRequest.httpBody ?? Data(), encoding: .utf8) {
                print("[SpotifyService] add tracks request body: \(reqBody)")
            }
            if let respBody = String(data: addData, encoding: .utf8) {
                print("[SpotifyService] add tracks response body: \(respBody)")
            }
            let statusCode = (addResponse as? HTTPURLResponse)?.statusCode ?? 0
            print("[SpotifyService] Failed to add tracks – status \(statusCode)")
            throw SpotifyError.apiError("Failed to add tracks to playlist. Status: \(statusCode)")
        }

        print("[SpotifyService] Successfully created playlist and added tracks!")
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
    let external_ids: [String: String]?
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case durationMs = "duration_ms"
        case artists
        case album
        case previewUrl = "preview_url"
        case externalUrls = "external_urls"
        case external_ids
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



struct SpotifyPlaylistObject: Codable {
    let id: String
    let name: String
    let description: String?
    let owner: SpotifyUserObject
    let tracks: SpotifyTracksInfoObject
    let images: [SpotifyImageObject]
    let isPublic: Bool
    
    enum CodingKeys: String, CodingKey {
        case id, name, description, owner, tracks, images
        case isPublic = "public"
    }
}

struct SpotifyUserObject: Codable {
    let display_name: String?
    let id: String
}

struct SpotifyTracksInfoObject: Codable {
    let total: Int
}
