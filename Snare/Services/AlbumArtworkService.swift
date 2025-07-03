import Foundation

final class AlbumArtworkService {
    static let shared = AlbumArtworkService()
    private init() {}
    
    private var cache: [String: String] = [:]
    
    /// Returns cross-user compatible URL for album artwork.
    func getArtworkUrl(album: String, artist: String) async -> String {
        let key = "\(artist)|\(album)"
        if let cached = cache[key] {
            return cached
        }
        // 1. Try MusicBrainz service (with CAA and fallback internals).
        let url = await MusicBrainzAlbumService.shared.getArtworkUrl(artist: artist, album: album)
        if !url.isEmpty {
            cache[key] = url
            return url
        }
        // 2. Fallback to iTunes Search
        if let itunes = await getiTunesArtwork(artist: artist, album: album) {
            cache[key] = itunes
            return itunes
        }
        return ""
    }
    
    private func getiTunesArtwork(artist: String, album: String) async -> String? {
        let query = "\(artist) \(album)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty,
              let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        let urlString = "https://itunes.apple.com/search?term=\(encoded)&media=music&entity=album&limit=1"
        guard let url = URL(string: urlString) else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let results = json["results"] as? [[String: Any]],
               let first = results.first,
               let art100 = first["artworkUrl100"] as? String {
                return art100.replacingOccurrences(of: "100x100bb.jpg", with: "300x300bb.jpg")
            }
        } catch {
            print("AlbumArtworkService iTunes fallback failed: \(error)")
        }
        return nil
    }
} 