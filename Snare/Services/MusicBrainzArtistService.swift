import Foundation

final class MusicBrainzArtistService {
    static let shared = MusicBrainzArtistService()
    private init() {}
    
    struct MusicBrainzArtistSearchResponse: Codable {
        let artists: [MusicBrainzArtist]
    }
    
    struct MusicBrainzArtist: Codable {
        let id: String
        let name: String
    }
    
    func searchArtists(query: String, limit: Int = 10) async throws -> [String] {
        guard let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return []
        }
        let urlString = "https://musicbrainz.org/ws/2/artist/?query=\(encodedQuery)&fmt=json&limit=\(limit)"
        guard let url = URL(string: urlString) else { return [] }
        var request = URLRequest(url: url)
        request.setValue("SnareApp/1.0 (your@email.com)", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(MusicBrainzArtistSearchResponse.self, from: data)
        return response.artists.map { $0.name }
    }
} 