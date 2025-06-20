import Foundation

struct FavoriteDisplayInfo: Codable, Hashable {
    let title: String
    let subtitle: String?
    let albumArtUrl: String?
    
    // Optional fields for more context
    let itemId: String?
    let spotifyId: String?
    let appleMusicId: String?
    let artist: String?
    let album: String?
} 