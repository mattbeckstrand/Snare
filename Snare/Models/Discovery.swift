import Foundation

struct Discovery: Identifiable, Codable, Hashable {
    let id: UUID
    let userId: String
    let itemType: String
    let itemId: String
    let title: String?
    let artist: String?
    let album: String?
    let message: String?
    let metadata: String?
    let createdAt: Date
    var user: Profile? // For joined queries

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case itemType = "item_type"
        case itemId = "item_id"
        case title, artist, album, message, metadata
        case createdAt = "created_at"
        case user
    }
}

extension Discovery {
    func toSong() -> Song? {
        guard let title = title, let artist = artist else { return nil }

        let songId = UUID(uuidString: itemId) ?? UUID()
        
        // Extract album art URL from metadata if available
        let albumArtUrl = MetadataParser.extractArtworkUrl(from: metadata) ?? ""
        
        return Song(
            id: songId,
            title: title,
            artist: artist,
            album: album ?? "",
            albumArtUrl: albumArtUrl,
            duration: 0.0,
            genre: nil,
            releaseDate: nil,
            createdAt: createdAt,
            spotifyId: nil,
            appleMusicId: nil,
            previewUrl: nil,
            externalUrls: nil,
            playedAt: nil,
            isrc: nil,
            about: message
        )
    }

    func toAlbum() -> Album? {
        guard itemType == "album" else { return nil }

        let albumId = UUID(uuidString: itemId) ?? UUID()
        // Attempt to extract artworkUrl from metadata
        let artworkUrl = MetadataParser.extractArtworkUrl(from: metadata) ?? ""

        let albumTitle = album ?? title ?? ""
        let albumArtist = artist ?? ""

        return Album(
            id: albumId,
            title: albumTitle,
            artist: albumArtist,
            artworkUrl: artworkUrl,
            releaseDate: nil,
            totalTracks: nil,
            genres: nil,
            createdAt: createdAt,
            appleMusicId: nil,
            spotifyId: nil,
            previewUrl: nil,
            externalUrls: nil
        )
    }
} 