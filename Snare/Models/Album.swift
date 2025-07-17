import Foundation

struct Album: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    let title: String
    let artist: String
    let artworkUrl: String
    let releaseDate: Date?
    let totalTracks: Int?
    let genres: [String]?
    let createdAt: Date
    
    // Platform-specific IDs
    let appleMusicId: String?
    let spotifyId: String?
    
    // Preview and external URLs
    let previewUrl: String?
    let externalUrls: [String: String]?
    
    enum CodingKeys: String, CodingKey {
        case id
        case title
        case artist
        case artworkUrl = "artwork_url"
        case releaseDate = "release_date"
        case totalTracks = "total_tracks"
        case genres
        case createdAt = "created_at"
        case appleMusicId = "apple_music_id"
        case spotifyId = "spotify_id"
        case previewUrl = "preview_url"
        case externalUrls = "external_urls"
    }
}

extension Album {
    var genre: String? { genres?.first }
    var trackCount: Int? { totalTracks }
} 
