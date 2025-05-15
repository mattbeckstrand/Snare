import Foundation

struct User: Identifiable, Codable {
    let id: String
    let username: String
    let displayName: String?
    let avatarUrl: String?
    let bio: String?
    let websiteLinks: [String]?
    let primaryMusicPlatformID: String?
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case username
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
        case bio
        case websiteLinks = "website_links"
        case primaryMusicPlatformID = "primary_music_platform_id"
        case createdAt = "created_at"
    }
    
    init(id: String, email: String?) {
        self.id = id
        self.username = ""
        self.displayName = nil
        self.avatarUrl = nil
        self.bio = nil
        self.websiteLinks = nil
        self.primaryMusicPlatformID = nil
        self.createdAt = Date()
    }
} 