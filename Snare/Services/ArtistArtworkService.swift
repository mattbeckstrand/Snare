import Foundation

actor ArtistArtworkService {
    static let shared = ArtistArtworkService()
    private init() {}
    
    // Simple in-memory cache to avoid duplicate network requests
    private var cache: [String: String] = [:]
    private let spotifyAuthService = SpotifyAuthService.shared
    
    /// Public helper that always returns *some* URL string (may be a data URI placeholder)
    /// - Parameter artist: The human-readable artist name
    /// - Returns: URL string for an image that can safely be loaded cross-user
    func getArtworkUrl(for artist: String) async -> String {
        print("[ArtistArtwork] getArtworkUrl called for: '\(artist)'")
        // Return cached value if we already looked this artist up this session
        if let cached = cache[artist] {
            print("[ArtistArtwork] Using cached result for: \(artist)")
            return cached
        }
        
        // 1️⃣ Try Spotify Web API (fast, reliable, high-quality)
        if let spotifyUrl = await getSpotifyArtwork(artist: artist) {
            print("[ArtistArtwork] ✅ Got Spotify URL, caching: \(spotifyUrl)")
            cache[artist] = spotifyUrl
            return spotifyUrl
        }
        
        // 2️⃣ Fallback to iTunes Search (shared helper, no auth required)
        print("[ArtistArtwork] Trying iTunes for: \(artist)")
        let itunesUrl = await ItunesArtworkService.shared.lookup(term: artist, entity: "musicArtist")
        if !itunesUrl.isEmpty {
            print("[ArtistArtwork] ✅ Got iTunes URL, caching: \(itunesUrl)")
            cache[artist] = itunesUrl
            return itunesUrl
        }
        
        // 3️⃣ Ultimate fallback – generate a local placeholder so UI always has something
        print("[ArtistArtwork] Using placeholder for: \(artist)")
        let placeholder = createLocalPlaceholder(artist: artist)
        cache[artist] = placeholder
        return placeholder
    }
    
    // MARK: - Private helpers
    
    private func getSpotifyArtwork(artist: String) async -> String? {
        print("[ArtistArtwork] Trying Spotify for: \(artist)")
        guard let accessToken = await spotifyAuthService.getAppAccessToken() else { 
            print("[ArtistArtwork] ❌ No app access token available")
            return nil 
        }
        print("[ArtistArtwork] ✅ Got app access token, searching...")
        var components = URLComponents(string: "https://api.spotify.com/v1/search")!
        components.queryItems = [
            URLQueryItem(name: "q", value: artist),
            URLQueryItem(name: "type", value: "artist"),
            URLQueryItem(name: "limit", value: "1")
        ]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 10
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { 
                print("[ArtistArtwork] ❌ Spotify API error: \((response as? HTTPURLResponse)?.statusCode ?? -1)")
                return nil 
            }
            let decoded = try JSONDecoder().decode(SpotifyArtistSearchResponse.self, from: data)
            if let artistItem = decoded.artists.items.first {
                print("[ArtistArtwork] ✅ Found Spotify artist with \(artistItem.images.count) images")
                // 1️⃣ Prefer a square image if one exists (width == height)
                if let squareUrl = artistItem.images.first(where: { ($0.width ?? 0) == ($0.height ?? 0) })?.url {
                    print("[ArtistArtwork] Using square image: \(squareUrl)")
                    return squareUrl
                }
                // 2️⃣ Otherwise fall back to the largest image as before
                if let largestUrl = artistItem.images.max(by: { ($0.width ?? 0) < ($1.width ?? 0) })?.url {
                    print("[ArtistArtwork] Using largest image: \(largestUrl)")
                    return largestUrl
                }
            } else {
                print("[ArtistArtwork] ❌ No Spotify results for: \(artist)")
            }
        } catch {
            print("[ArtistArtwork] ❌ Spotify search error: \(error)")
        }
        return nil
    }
    
    /// Create a data-URI SVG placeholder (no external dependencies)
    private func createLocalPlaceholder(artist: String) -> String {
        let displayText = artist.isEmpty ? "♪" : String(artist.prefix(2)).uppercased()
        let colors = ["4f46e5", "7c3aed", "db2777", "dc2626", "ea580c", "059669", "0891b2", "1d4ed8"]
        let colorIndex = abs(artist.hashValue) % colors.count
        let bgColor = colors[colorIndex]
        let svg = """
        <svg width=\"300\" height=\"300\" xmlns=\"http://www.w3.org/2000/svg\">
            <rect width=\"300\" height=\"300\" fill=\"#\(bgColor)\"/>
            <text x=\"150\" y=\"170\" font-family=\"Arial, sans-serif\" font-size=\"72\" font-weight=\"bold\" text-anchor=\"middle\" fill=\"white\">\(displayText)</text>
        </svg>
        """
        if let data = svg.data(using: .utf8) {
            return "data:image/svg+xml;base64,\(data.base64EncodedString())"
        }
        return ""
    }
}

// MARK: - Spotify Response Types (minimal)
private struct SpotifyArtistSearchResponse: Codable {
    let artists: SpotifyArtistPaging
}

private struct SpotifyArtistPaging: Codable {
    let items: [SpotifyArtistItem]
}

private struct SpotifyArtistItem: Codable {
    let images: [SpotifyImageObject]
} 