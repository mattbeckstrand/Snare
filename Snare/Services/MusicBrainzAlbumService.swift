import Foundation

final class MusicBrainzAlbumService {
    static let shared = MusicBrainzAlbumService()
    private init() {}
    
    struct MusicBrainzAlbumSearchResponse: Codable {
        let releases: [MusicBrainzRelease]
    }
    
    struct MusicBrainzRelease: Codable {
        let id: String
        let title: String
        let artistCredit: [ArtistCredit]?
        let date: String?
        
        enum CodingKeys: String, CodingKey {
            case id, title, date
            case artistCredit = "artist-credit"
        }
    }
    
    struct ArtistCredit: Codable {
        let name: String
        let artist: Artist
    }
    
    struct Artist: Codable {
        let id: String
        let name: String
    }
    
    func searchAlbums(query: String, limit: Int = 10) async throws -> [Album] {
        guard let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return []
        }
        let urlString = "https://musicbrainz.org/ws/2/release/?query=\(encodedQuery)&fmt=json&limit=\(limit)"
        guard let url = URL(string: urlString) else { return [] }
        var request = URLRequest(url: url)
        request.setValue("SnareApp/1.0 (your@email.com)", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(MusicBrainzAlbumSearchResponse.self, from: data)
        return response.releases.map { release in
            let albumArtUrl = "https://coverartarchive.org/release/\(release.id)/front-250"
            return Album(
                id: UUID(),
                title: release.title,
                artist: release.artistCredit?.first?.name ?? "Unknown Artist",
                artworkUrl: albumArtUrl,
                releaseDate: nil, // Could parse from release.date
                totalTracks: nil,
                genres: nil,
                createdAt: Date(),
                appleMusicId: nil,
                spotifyId: nil,
                previewUrl: nil,
                externalUrls: ["musicbrainz": "https://musicbrainz.org/release/\(release.id)"]
            )
        }
    }
} 