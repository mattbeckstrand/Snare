import Foundation
import MusicKit

struct Playlist: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let description: String?
    let artworkUrl: String?
    let owner: String?
    let platform: String // "spotify" or "apple_music"
    let platformId: String // The ID from the platform
    let trackCount: Int
    let isPublic: Bool
    let createdAt: Date?
    let updatedAt: Date?
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case description
        case artworkUrl = "artwork_url"
        case owner
        case platform
        case platformId = "platform_id"
        case trackCount = "track_count"
        case isPublic = "is_public"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
    
    static func == (lhs: Playlist, rhs: Playlist) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Platform-specific playlist structures

struct SpotifyPlaylistResponse: Codable {
    let items: [SpotifyPlaylistItem]
    let total: Int
}

struct SpotifyPlaylistItem: Codable {
    let id: String
    let name: String
    let description: String?
    let images: [SpotifyImage]
    let owner: SpotifyPlaylistOwner
    let tracks: SpotifyPlaylistTracks
    let isPublic: Bool
    let snapshot_id: String
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case description
        case images
        case owner
        case tracks
        case isPublic = "public"
        case snapshot_id
    }
}

struct SpotifyPlaylistOwner: Codable {
    let display_name: String
    let id: String
}

struct SpotifyPlaylistTracks: Codable {
    let total: Int
}

struct SpotifyImage: Codable {
    let url: String
    let height: Int?
    let width: Int?
}

// Apple Music playlist structure (using MusicKit)
struct AppleMusicPlaylistInfo {
    let id: String
    let name: String
    let description: String?
    let artwork: MusicKit.Artwork?
    let curatorName: String?
    let trackCount: Int
    let isPublic: Bool
} 