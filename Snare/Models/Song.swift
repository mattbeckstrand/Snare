import Foundation

struct Song: Identifiable, Codable, Hashable {
    let id: UUID
    let title: String
    let artist: String
    let album: String
    let albumArtUrl: String
    let duration: Double
    let genre: String?
    let releaseDate: Date?
    let createdAt: Date
    let spotifyId: String?
    let appleMusicId: String?
    let previewUrl: String?
    let externalUrls: [String: String]?
    let playedAt: Date?
    
    var artworkURL: URL? {
        if albumArtUrl.hasPrefix("http") {
            return URL(string: albumArtUrl)
        }
        return nil
    }
    
    enum CodingKeys: String, CodingKey {
        case id
        case title
        case artist
        case album
        case albumArtUrl = "album_art_url"
        case duration
        case genre
        case releaseDate = "release_date"
        case createdAt = "created_at"
        case spotifyId = "spotify_id"
        case appleMusicId = "apple_music_id"
        case previewUrl = "preview_url"
        case externalUrls = "external_urls"
        case playedAt = "played_at"
    }
} 