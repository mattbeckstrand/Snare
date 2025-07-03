import Foundation

final class ArtistArtworkService {
    static let shared = ArtistArtworkService()
    private init() {}
    
    // Simple in-memory cache to avoid duplicate network requests
    private var cache: [String: String] = [:]
    private let spotifyAuthService = SpotifyAuthService.shared
    
    /// Public helper that always returns *some* URL string (may be a data URI placeholder)
    /// - Parameter artist: The human-readable artist name
    /// - Returns: URL string for an image that can safely be loaded cross-user
    func getArtworkUrl(for artist: String) async -> String {
        // Return cached value if we already looked this artist up this session
        if let cached = cache[artist] {
            return cached
        }
        
        // 1️⃣ Try Spotify Web API (fast, reliable, high-quality)
        if let spotifyUrl = await getSpotifyArtwork(artist: artist) {
            cache[artist] = spotifyUrl
            return spotifyUrl
        }
        
        // 2️⃣ Fallback to iTunes Search (no auth required)
        if let itunesUrl = await getiTunesArtwork(artist: artist), !itunesUrl.isEmpty {
            cache[artist] = itunesUrl
            return itunesUrl
        }
        
        // 3️⃣ Ultimate fallback – generate a local placeholder so UI always has something
        let placeholder = createLocalPlaceholder(artist: artist)
        cache[artist] = placeholder
        return placeholder
    }
    
    // MARK: - Private helpers
    
    private func getSpotifyArtwork(artist: String) async -> String? {
        guard let accessToken = await spotifyAuthService.getAppAccessToken() else { return nil }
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
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            let decoded = try JSONDecoder().decode(SpotifyArtistSearchResponse.self, from: data)
            if let artistItem = decoded.artists.items.first, let imageUrl = artistItem.images.max(by: { ($0.width ?? 0) < ($1.width ?? 0) })?.url {
                return imageUrl
            }
        } catch {
            print("❌ Spotify artwork lookup failed for \(artist): \(error.localizedDescription)")
        }
        return nil
    }
    
    /// Lightweight public iTunes Search API (no auth) – returns 100x100 but we upgrade to 300x300
    private func getiTunesArtwork(artist: String) async -> String? {
        let query = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty,
              let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        let urlString = "https://itunes.apple.com/search?term=\(encoded)&media=music&entity=musicArtist&limit=1"
        guard let url = URL(string: urlString) else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let results = json["results"] as? [[String: Any]],
               let first = results.first,
               let art100 = first["artworkUrl100"] as? String {
                // Upgrade resolution if possible
                return art100.replacingOccurrences(of: "100x100bb.jpg", with: "300x300bb.jpg")
            }
        } catch {
            print("❌ iTunes artwork lookup failed for \(artist): \(error.localizedDescription)")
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