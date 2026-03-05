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
    func getRecentlyPlayed(limit: Int = 50, after: Date? = nil) async throws -> [Song] {
        guard let accessToken = await authService.getAccessToken() else {
            throw SpotifyError.notAuthorized
        }
        
        var components = URLComponents(string: "https://api.spotify.com/v1/me/player/recently-played")!
        components.queryItems = [
            URLQueryItem(name: "limit", value: String(limit))
        ]
        
        if let afterDate = after {
            let afterTimestamp = Int(afterDate.timeIntervalSince1970 * 1000)
            components.queryItems?.append(URLQueryItem(name: "after", value: String(afterTimestamp)))
        }
        
        guard let url = components.url else {
            throw SpotifyError.apiError("Invalid URL")
        }
        
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 12
        
        let (data, urlResponse) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = urlResponse as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw SpotifyError.apiError("Failed to fetch recently played tracks.")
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
        guard let topTracksUrl = URL(string: "https://api.spotify.com/v1/me/top/tracks?limit=5&time_range=short_term") else { return [] }
        var topTracksRequest = URLRequest(url: topTracksUrl)
        topTracksRequest.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (topTracksData, topTracksResp) = try await URLSession.shared.data(for: topTracksRequest)
        if let http = topTracksResp as? HTTPURLResponse {
            if http.statusCode == 204 { // No Content
                print("[SpotifyService] Top tracks returned 204 No Content; using genre seeds for recommendations")
            } else if !(200...299).contains(http.statusCode) {
                print("[SpotifyService] Top tracks HTTP \(http.statusCode); using genre seeds for recommendations")
            }
        }
        var seedTracks = ""
        if !topTracksData.isEmpty {
            if let top = try? JSONDecoder().decode(SpotifyPagingObject<SpotifyTrackObject>.self, from: topTracksData) {
                seedTracks = top.items.prefix(5).map { $0.id }.joined(separator: ",")
            } else {
                print("[SpotifyService] Failed to decode top tracks JSON; falling back to genre seeds")
            }
        }
        
        // Get recommendations based on top tracks
        var components = URLComponents(string: "https://api.spotify.com/v1/recommendations")!
        var query: [URLQueryItem] = [URLQueryItem(name: "limit", value: "20")]
        if seedTracks.isEmpty {
            // Fallback to popular genre seeds when user has no top tracks
            query.append(URLQueryItem(name: "seed_genres", value: "pop,hip-hop,rock"))
        } else {
            query.append(URLQueryItem(name: "seed_tracks", value: seedTracks))
        }
        // Prefer user's country market for relevance
        let country = Locale.current.region?.identifier.uppercased() ?? "US"
        query.append(URLQueryItem(name: "market", value: country))
        components.queryItems = query
        
        guard let url = components.url else {
            throw SpotifyError.apiError("Invalid URL")
        }
        
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: request)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            print("[SpotifyService] Recommendations HTTP \(http.statusCode)")
            return []
        }
        guard !data.isEmpty else {
            print("[SpotifyService] Recommendations returned empty body")
            return []
        }
        guard let response = try? JSONDecoder().decode(SpotifyRecommendationsResponse.self, from: data) else {
            print("[SpotifyService] Failed to decode recommendations JSON")
            return []
        }
        var songs: [Song] = []
        for track in response.tracks {
            let song = await convertToAppSong(track)
            songs.append(song)
        }
        return songs
    }
    
    // MARK: - Genre-seeded Album Recommendations (Client Credentials)
    
    /// Fetch recommended albums based on genre seeds without requiring a Spotify login
    /// - Parameters:
    ///   - genres: Human-readable genres selected during onboarding
    ///   - limit: Maximum number of unique albums to return
    /// - Returns: Array of unique `Album` objects
    func fetchRecommendedAlbumsForGenres(genres: [String], limit: Int = 20) async throws -> [Album] {
        let seedGenres = mapGenresToSpotifySeeds(genres)
        guard !seedGenres.isEmpty else { return [] }
        let seeds = seedGenres.prefix(5).joined(separator: ",")
        let accessToken = try await getClientCredentialsToken()
        
        var components = URLComponents(string: "https://api.spotify.com/v1/recommendations")!
        var query: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: "100"), // fetch enough tracks to dedupe into albums
            URLQueryItem(name: "seed_genres", value: seeds)
        ]
        let country = Locale.current.region?.identifier.uppercased() ?? "US"
        query.append(URLQueryItem(name: "market", value: country))
        components.queryItems = query
        
        guard let url = components.url else {
            throw SpotifyError.apiError("Invalid URL")
        }
        
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            return []
        }
        guard !data.isEmpty else { return [] }
        guard let recs = try? JSONDecoder().decode(SpotifyRecommendationsResponse.self, from: data) else {
            return []
        }
        
        var seenAlbumIds: Set<String> = []
        var albums: [Album] = []
        for track in recs.tracks {
            let albumObj = track.album
            let albumId = albumObj.id
            if seenAlbumIds.contains(albumId) { continue }
            seenAlbumIds.insert(albumId)
            let appAlbum = await convertToAppAlbum(albumObj)
            albums.append(appAlbum)
            if albums.count >= limit { break }
        }
        
        return albums
    }
    
    /// Map human-readable onboarding genres to Spotify seed genres
    private func mapGenresToSpotifySeeds(_ genres: [String]) -> [String] {
        // Minimal mapping for our onboarding set to Spotify seed genre slugs
        let mapping: [String: String] = [
            "Pop": "pop",
            "Hip-Hop/Rap": "hip-hop",
            "R&B/Soul": "r-n-b",
            "Rock": "rock",
            "Alternative/Indie": "indie",
            "Electronic/Dance": "dance",
            "House/Techno": "house",
            "Country": "country",
            "Folk/Singer-Songwriter": "folk",
            "Jazz": "jazz",
            "Classical": "classical",
            "Metal": "metal",
            "Punk/Hardcore": "punk",
            "Latin": "latin",
            "K-Pop/J-Pop": "k-pop",
            "Afrobeat": "afrobeat",
            "Reggae/Dancehall": "reggae",
            "Soundtrack": "movies"
        ]
        var seeds: [String] = []
        for g in genres {
            if let mapped = mapping[g] {
                seeds.append(mapped)
            } else {
                let simplified = g.lowercased().replacingOccurrences(of: " ", with: "-")
                seeds.append(simplified)
            }
        }
        // Deduplicate while preserving order
        var seen: Set<String> = []
        let unique = seeds.filter { seed in
            if seen.contains(seed) { return false }
            seen.insert(seed)
            return true
        }
        return unique
    }
    
    // MARK: - Library Management
    
    /// Add a track to the user's Spotify library
    func addTrackToLibrary(trackId: String) async throws {
        guard let accessToken = await authService.getAccessToken() else {
            throw SpotifyError.notAuthorized
        }
        
        guard let url = URL(string: "https://api.spotify.com/v1/me/tracks") else {
            throw SpotifyError.apiError("Invalid URL")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")

        let body = ["ids": [trackId]]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (_, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw SpotifyError.apiError("Failed to add track to library")
        }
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

    /// Get tracks for a Spotify album by ID
    /// - Parameter albumId: Spotify album ID (e.g., 4xkM0BwLM9H2IUcbYzpcXU)
    /// - Returns: Array of songs in that album
    func getAlbumTracks(albumId: String) async throws -> [Song] {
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
        var components = URLComponents(string: "https://api.spotify.com/v1/albums/\(albumId)/tracks")!
        components.queryItems = [
            URLQueryItem(name: "limit", value: "50")
        ]
        guard let url = components.url else {
            throw SpotifyError.apiError("Invalid URL")
        }
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await URLSession.shared.data(for: request)

        struct SpotifyAlbumTracksResponse: Codable { let items: [SpotifyTrackObject] }
        let response = try JSONDecoder().decode(SpotifyAlbumTracksResponse.self, from: data)

        var songs: [Song] = []
        for track in response.items {
            let song = await convertToAppSong(track)
            songs.append(song)
        }
        return songs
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
        guard let url = URL(string: "https://api.spotify.com/v1/me/player/play") else {
            throw SpotifyError.apiError("Invalid URL")
        }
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
    
    private func parseSpotifyReleaseDateString(_ s: String) -> Date? {
        // Spotify can return yyyy-MM-dd, yyyy-MM, or yyyy
        let fmts = ["yyyy-MM-dd", "yyyy-MM", "yyyy"]
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        for f in fmts {
            df.dateFormat = f
            if let d = df.date(from: s) { return d }
        }
        return nil
    }

    private func convertToAppSong(_ track: SpotifyTrackObject, playedAt: Date? = nil) async -> Song {
        // Prepare core fields
        let title = track.name
        let artistNamesArr = track.artists.map { $0.name }
        let artistIDsArr = track.artists.map { $0.id }
        let artist = artistNamesArr.first ?? ""
        let album = track.album.name
        let albumArtUrl = track.album.images.first?.url ?? ""
        let durationSeconds = Double(track.durationMs) / 1000.0

        // Use content-based canonical ID instead of platform-specific ID
        let stableId = CanonicalIDService.songID(
            title: title,
            artist: artist,
            album: album,
            duration: durationSeconds
        )
        let genre = track.album.genres?.first ?? ""
        let releaseDate: Date? = {
            if let dateString = track.album.releaseDate {
                return parseSpotifyReleaseDateString(dateString)
            }
            return nil
        }()
        let createdAt = Date()
        
        // Extract ISRC from external_ids if available
        let isrc = track.external_ids?["isrc"]
        
        return Song(
            id: stableId,
            title: title,
            artist: artist,
            album: album,
            albumArtUrl: albumArtUrl,
            duration: durationSeconds,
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
            artistNames: artistNamesArr,
            about: nil,
            isExplicit: track.explicit
        )
    }

    private func convertToAppAlbum(_ album: SpotifyAlbumObject) async -> Album {
        let releaseDate: Date? = {
            if let dateString = album.releaseDate {
                return parseSpotifyReleaseDateString(dateString)
            }
            return nil
        }()
        
        // Extract artist names from the artists array
        let artistNames = album.artists?.map { $0.name } ?? []
        let artistString = artistNames.joined(separator: ", ")
        
        let artworkUrl = album.images.first?.url ?? ""
        
        // Use content-based canonical ID instead of random UUID
        let canonicalId = CanonicalIDService.albumID(title: album.name, artist: artistString)
        
        return Album(
            id: canonicalId,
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
        // Use client credentials flow for public data (no user auth required)
        let accessToken: String
        do {
            accessToken = try await getClientCredentialsToken()
        } catch {
            return []
        }

        // Prefer user's country for better relevance
        let country = Locale.current.region?.identifier.uppercased() ?? "US"

        // Fetch a larger page so we can rank/filter by popularity and recency
        let fetchLimit = min(50, max(limit * 3, 20))
        let urlString = "https://api.spotify.com/v1/browse/new-releases?limit=\(fetchLimit)&offset=\(offset)&country=\(country)"
        guard let url = URL(string: urlString) else { return [] }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, _) = try await URLSession.shared.data(for: request)

        struct NewReleasesResponse: Codable { let albums: AlbumsContainer }
        struct AlbumsContainer: Codable { let items: [SpotifyAlbum] }
        struct SpotifyAlbum: Codable {
            let id: String
            let name: String
            let artists: [SpotifyArtist]
            let images: [SpotifyImage]
            let release_date: String
            let total_tracks: Int
        }
        struct SpotifyArtist: Codable { let id: String?; let name: String }
        struct SpotifyImage: Codable { let url: String; let height: Int?; let width: Int? }

        let response = try JSONDecoder().decode(NewReleasesResponse.self, from: data)

        // Gather up to 50 artist IDs to rank by artist popularity
        let artistIds: [String] = response.albums.items.compactMap { $0.artists.first?.id }.prefix(50).map { $0 }
        var popularityByArtistId: [String: Int] = [:]
        if !artistIds.isEmpty {
            do {
                // Batch fetch artist popularity
                let idsParam = artistIds.joined(separator: ",")
                var artistsReq = URLRequest(url: URL(string: "https://api.spotify.com/v1/artists?ids=\(idsParam)")!)
                artistsReq.httpMethod = "GET"
                artistsReq.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
                let (artistsData, _) = try await URLSession.shared.data(for: artistsReq)
                struct ArtistsResponse: Codable { let artists: [ArtistObj] }
                struct ArtistObj: Codable { let id: String; let popularity: Int }
                let artistsRes = try JSONDecoder().decode(ArtistsResponse.self, from: artistsData)
                for a in artistsRes.artists { popularityByArtistId[a.id] = a.popularity }
            } catch {
                // Ignore popularity ranking on failure
            }
        }

        // Robust release date parsing handling year and year-month formats
        func parseReleaseDate(_ s: String) -> Date? {
            let fmts = ["yyyy-MM-dd", "yyyy-MM", "yyyy"]
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            for f in fmts {
                df.dateFormat = f
                if let d = df.date(from: s) { return d }
            }
            return nil
        }

        let now = Date()
        let ranked: [(Album, Int /*daysSince*/, Int /*artistPopularity*/)] = response.albums.items.compactMap { album in
            let releaseDate = parseReleaseDate(album.release_date)
            let daysSince = releaseDate.map { Calendar.current.dateComponents([.day], from: $0, to: now).day ?? 999 } ?? 999
            let artistId = album.artists.first?.id ?? ""
            let artistPopularity = popularityByArtistId[artistId] ?? 0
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
            return (albumObj, daysSince, artistPopularity)
        }

        // Filter to reasonably new (<= 365 days), then sort by recency and artist popularity
        // Primary: strict 90-day window
        let primary90 = ranked.filter { $0.1 <= 90 }.sorted { lhs, rhs in
            if lhs.1 == rhs.1 { return lhs.2 > rhs.2 }
            return lhs.1 < rhs.1
        }
        if !primary90.isEmpty {
            return Array(primary90.prefix(limit)).map { $0.0 }
        }
        // If still empty, retry without country and apply 90-day window again
        var sorted: [(Album, Int, Int)] = []
        do {
            let fallbackURL = "https://api.spotify.com/v1/browse/new-releases?limit=\(fetchLimit)&offset=\(offset)"
            guard let fallbackUrl = URL(string: fallbackURL) else { return [] }
            var fallbackReq = URLRequest(url: fallbackUrl)
            fallbackReq.httpMethod = "GET"
            fallbackReq.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            let (fallbackData, _) = try await URLSession.shared.data(for: fallbackReq)
            let fallbackResp = try JSONDecoder().decode(NewReleasesResponse.self, from: fallbackData)
            let ranked2: [(Album, Int, Int)] = fallbackResp.albums.items.compactMap { album in
                let releaseDate = parseReleaseDate(album.release_date)
                let daysSince = releaseDate.map { Calendar.current.dateComponents([.day], from: $0, to: now).day ?? 999 } ?? 999
                let artistId = album.artists.first?.id ?? ""
                let pop = popularityByArtistId[artistId] ?? 0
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
                return (albumObj, daysSince, pop)
            }
            let fallback90 = ranked2.filter { $0.1 <= 90 }.sorted { lhs, rhs in
                if lhs.1 == rhs.1 { return lhs.2 > rhs.2 }
                return lhs.1 < rhs.1
            }
            if !fallback90.isEmpty {
                return Array(fallback90.prefix(limit)).map { $0.0 }
            }
            // Last resort: use broader set (could include >90 days) to avoid an empty UI
            sorted = ranked2.sorted { lhs, rhs in
                if lhs.1 == rhs.1 { return lhs.2 > rhs.2 }
                return lhs.1 < rhs.1
            }
        } catch {
            // Ignore and fall back to original set ranked by recency/popularity (could be empty)
        }
        if sorted.isEmpty {
            // 2) Retry without country parameter
            return []
        }
        return Array(sorted.prefix(limit)).map { $0.0 }
    }
    
    // MARK: - Editorial: New Music Friday
    
    /// Fetch recent albums featured on Spotify's regional "New Music Friday" editorial playlist
    /// Uses client-credentials (no user auth). Extracts unique albums from the playlist's tracks
    /// and sorts them by release date (most recent first).
    func fetchNewMusicFridayAlbums(limit: Int = 20) async throws -> [Album] {
        let accessToken = try await getClientCredentialsToken()
        let country = Locale.current.region?.identifier.uppercased() ?? "US"

        // 1) Find the regional New Music Friday playlist via search
        var searchComponents = URLComponents(string: "https://api.spotify.com/v1/search")!
        searchComponents.queryItems = [
            URLQueryItem(name: "q", value: "New Music Friday"),
            URLQueryItem(name: "type", value: "playlist"),
            URLQueryItem(name: "market", value: country),
            URLQueryItem(name: "limit", value: "20")
        ]
        guard let searchUrl = searchComponents.url else { return [] }
        var searchReq = URLRequest(url: searchUrl)
        searchReq.httpMethod = "GET"
        searchReq.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (searchData, _) = try await URLSession.shared.data(for: searchReq)
        struct PlaylistSearchResponse: Codable {
            struct PlaylistsContainer: Codable { let items: [PlaylistItem] }
            struct PlaylistItem: Codable {
                let id: String
                let name: String
                let owner: Owner
            }
            struct Owner: Codable { let id: String; let display_name: String? }
            let playlists: PlaylistsContainer
        }
        guard let searchRes = try? JSONDecoder().decode(PlaylistSearchResponse.self, from: searchData) else {
            return []
        }

        // Prefer playlists owned by Spotify and whose name contains "New Music Friday"
        let candidates = searchRes.playlists.items.filter { item in
            item.name.lowercased().contains("new music friday") && (item.owner.id == "spotify" || (item.owner.display_name ?? "").lowercased() == "spotify")
        }
        guard let chosen = candidates.first ?? searchRes.playlists.items.first else { return [] }
        let playlistId = chosen.id
        print("[SpotifyService] New Music Friday chosen playlist=\(chosen.name) owner=\(chosen.owner.display_name ?? chosen.owner.id)")

        // 2) Fetch tracks for the playlist
        var tracksComponents = URLComponents(string: "https://api.spotify.com/v1/playlists/\(playlistId)/tracks")!
        tracksComponents.queryItems = [URLQueryItem(name: "limit", value: "100"), URLQueryItem(name: "market", value: country)]
        guard let tracksUrl = tracksComponents.url else { return [] }
        var tracksReq = URLRequest(url: tracksUrl)
        tracksReq.httpMethod = "GET"
        tracksReq.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (tracksData, _) = try await URLSession.shared.data(for: tracksReq)
        struct PlaylistTracksResponse: Codable { let items: [Item] }
        struct Item: Codable { let track: SpotifyTrackObject? }
        guard let tracksRes = try? JSONDecoder().decode(PlaylistTracksResponse.self, from: tracksData) else { return [] }

        // 3) Extract unique albums from tracks
        var seenAlbumIds: Set<String> = []
        var albums: [Album] = []
        for item in tracksRes.items {
            guard let track = item.track else { continue }
            let albumObj = track.album
            let albumId = albumObj.id
            if seenAlbumIds.contains(albumId) { continue }
            seenAlbumIds.insert(albumId)
            let appAlbum = await convertToAppAlbum(albumObj)
            albums.append(appAlbum)
        }

        // 4) Sort by release date desc and limit
        let sorted = albums.sorted { (a, b) in
            (a.releaseDate ?? .distantPast) > (b.releaseDate ?? .distantPast)
        }
        let result = Array(sorted.prefix(limit))
        print("[SpotifyService] New Music Friday albums fetched=\(result.count)")
        return result
    }
    
    // MARK: - Popular Albums
    
    func fetchPopularAlbums(limit: Int = 20, offset: Int = 0) async throws -> [Album] {
        let accessToken = try await getClientCredentialsToken()
        
        // Get featured playlists first
        let playlistsUrl = "https://api.spotify.com/v1/browse/featured-playlists?limit=10"
        guard let playlistsURL = URL(string: playlistsUrl) else { return [] }

        var playlistRequest = URLRequest(url: playlistsURL)
        playlistRequest.httpMethod = "GET"
        playlistRequest.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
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
        
        var allAlbums: [Album] = []
        
        // Get tracks from the first few playlists
        for playlist in playlistResponse.playlists.items.prefix(3) {
            let tracksUrl = "https://api.spotify.com/v1/playlists/\(playlist.id)/tracks?limit=50"
            guard let tracksURL = URL(string: tracksUrl) else { continue }

            var tracksRequest = URLRequest(url: tracksURL)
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
                
            } catch {
            }
        }
        
        // Remove duplicates based on Spotify ID and limit results
        let deduped = Set(allAlbums.map { $0.spotifyId }).compactMap { id in
            allAlbums.first { $0.spotifyId == id }
        }
        let sliced = Array(deduped.dropFirst(offset).prefix(limit))
        let uniqueAlbums = sliced
        
        return uniqueAlbums
    }
    
    // MARK: - Client Credentials Flow
    
    private func getClientCredentialsToken() async throws -> String {
        guard let url = URL(string: "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/spotify-token") else {
            throw SpotifyError.apiError("Invalid URL")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        // Supabase edge function requires apikey & Authorization headers
        let anonKey = AppConfig.shared.supabaseAnonKey
        request.addValue(anonKey, forHTTPHeaderField: "apikey")
        request.addValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
        // Edge function expects JSON body with grant_type
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = #"{"grant_type":"client_credentials"}"#.data(using: .utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            let bodyPreview = String(data: data, encoding: .utf8) ?? "<non-utf8 body>"
            throw SpotifyError.notAuthorized
        }
        struct Response: Decodable { let access_token: String }
        return try JSONDecoder().decode(Response.self, from: data).access_token
    }
    
    /// Fetch multiple albums by Spotify IDs using client-credentials (no user auth)
    func fetchAlbumsBySpotifyIdsPublic(_ ids: [String]) async throws -> [Album] {
        if ids.isEmpty { return [] }
        let accessToken = try await getClientCredentialsToken()
        let country = Locale.current.region?.identifier.uppercased() ?? "US"
        
        // Spotify allows up to 20 IDs per request
        var orderedAlbums: [Album] = []
        let chunks: [[String]] = stride(from: 0, to: ids.count, by: 20).map { start in
            Array(ids[start..<min(start + 20, ids.count)])
        }
        
        for chunk in chunks {
            var components = URLComponents(string: "https://api.spotify.com/v1/albums")!
            components.queryItems = [
                URLQueryItem(name: "ids", value: chunk.joined(separator: ",")),
                URLQueryItem(name: "market", value: country)
            ]
            guard let url = components.url else { continue }
            var request = URLRequest(url: url)
            request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                continue
            }
            struct AlbumsResponse: Decodable { let albums: [SpotifyAlbumObject] }
            guard let decoded = try? JSONDecoder().decode(AlbumsResponse.self, from: data) else { continue }
            // Map to Album and preserve the order of input IDs
            var byId: [String: Album] = [:]
            for albumObj in decoded.albums {
                let appAlbum = await convertToAppAlbum(albumObj)
                byId[albumObj.id] = appAlbum
            }
            for inputId in chunk {
                if let a = byId[inputId] { orderedAlbums.append(a) }
            }
        }
        return orderedAlbums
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
            throw SpotifyError.notAuthorized
        }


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
        
        guard let httpCreateResponse = createResponse as? HTTPURLResponse, httpCreateResponse.statusCode == 201 else {
            if let body = String(data: createData, encoding: .utf8) {
            }
            let statusCode = (createResponse as? HTTPURLResponse)?.statusCode ?? 0
            throw SpotifyError.apiError("Failed to create playlist. Status: \(statusCode)")
        }

        let createdPlaylist = try JSONDecoder().decode(SpotifyPlaylistObject.self, from: createData)
        let newPlaylistId = createdPlaylist.id

        // 2. Find Spotify URIs for the tracks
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

        let addTracksUrl = URL(string: "https://api.spotify.com/v1/playlists/\(newPlaylistId)/tracks")!
        var addRequest = URLRequest(url: addTracksUrl)
        addRequest.httpMethod = "POST"
        addRequest.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        addRequest.addValue("application/json", forHTTPHeaderField: "Content-Type")

        let addBody: [String: Any] = ["uris": trackUris]
        addRequest.httpBody = try JSONSerialization.data(withJSONObject: addBody)

        let (addData, addResponse) = try await URLSession.shared.data(for: addRequest)

        guard let httpAddResponse = addResponse as? HTTPURLResponse, httpAddResponse.statusCode == 201 else {
            if let reqBody = String(data: addRequest.httpBody ?? Data(), encoding: .utf8) {
            }
            if let respBody = String(data: addData, encoding: .utf8) {
            }
            let statusCode = (addResponse as? HTTPURLResponse)?.statusCode ?? 0
            throw SpotifyError.apiError("Failed to add tracks to playlist. Status: \(statusCode)")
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
    let external_ids: [String: String]?
    let explicit: Bool?
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case durationMs = "duration_ms"
        case artists
        case album
        case previewUrl = "preview_url"
        case externalUrls = "external_urls"
        case external_ids
        case explicit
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
