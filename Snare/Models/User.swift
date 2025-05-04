import Foundation

struct User: Identifiable, Codable {
    let id: UUID
    let username: String
    let displayName: String?
    let avatarUrl: String?
    let bio: String?
    let primaryMusicPlatformID: UUID?
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case username
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
        case bio
        case primaryMusicPlatformID = "primary_music_platform_id"
        case createdAt = "created_at"
    }
} 