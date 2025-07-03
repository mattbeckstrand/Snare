import Foundation

final class MusicBrainzService {
    static let shared = MusicBrainzService()
    private init() {}
    
    struct MusicBrainzSearchResponse: Codable {
        let recordings: [MusicBrainzRecording]
    }
    
    struct MusicBrainzRecording: Codable {
        let id: String
        let title: String
        let artistCredit: [ArtistCredit]?
        let releases: [Release]?
        
        enum CodingKeys: String, CodingKey {
            case id, title
            case artistCredit = "artist-credit"
            case releases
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
    
    struct Release: Codable {
        let id: String
        let title: String
        let date: String?
    }
    
    func searchSongs(query: String, limit: Int = 10) async throws -> [Song] {
        guard let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return []
        }
        let urlString = "https://musicbrainz.org/ws/2/recording/?query=\(encodedQuery)&fmt=json&limit=\(limit)"
        guard let url = URL(string: urlString) else { return [] }
        var request = URLRequest(url: url)
        request.setValue("SnareApp/1.0 (your@email.com)", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(MusicBrainzSearchResponse.self, from: data)
        return response.recordings.map { recording in
            let releaseMBID = recording.releases?.first?.id
            let albumArtUrl = releaseMBID != nil ? "https://coverartarchive.org/release/\(releaseMBID!)/front-250" : ""
            
            let title = recording.title
            let artist = recording.artistCredit?.first?.name ?? "Unknown Artist"
            let album = recording.releases?.first?.title ?? "Unknown Album"
            
            let urlNamespace = UUID(uuidString: "6ba7b811-9dad-11d1-80b4-00c04fd430c8")!
            let stableId = UUIDv5.namespaceUUID(namespace: urlNamespace, name: "musicbrainz:\(artist):\(title):\(album)")
            
            return Song(
                id: stableId,
                title: title,
                artist: artist,
                album: album,
                albumArtUrl: albumArtUrl,
                duration: 0, // Not available from MusicBrainz recording
                genre: nil,
                releaseDate: nil, // Could parse from recording.releases?.first?.date
                createdAt: Date(),
                spotifyId: nil,
                appleMusicId: nil,
                previewUrl: nil,
                externalUrls: ["musicbrainz": "https://musicbrainz.org/recording/\(recording.id)"],
                playedAt: nil
            )
        }
    }
} 
