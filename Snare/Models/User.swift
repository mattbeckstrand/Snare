import Foundation

public struct User: Identifiable, Codable {
    public let id: String
    public let username: String
    public let displayName: String?
    public let avatarUrl: String?
    public let bio: String?
    public let websiteLinks: [String]?
    public let primaryMusicPlatformID: String?
    public let createdAt: Date
    
    public enum CodingKeys: String, CodingKey {
        case id
        case username
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
        case bio
        case websiteLinks = "website_links"
        case primaryMusicPlatformID = "primary_music_platform_id"
        case createdAt = "created_at"
    }
    
    public init(from profile: Profile) {
        self.id = profile.id
        self.username = profile.username ?? "Unknown"
        self.displayName = profile.displayName
        self.avatarUrl = profile.avatarURL
        self.bio = profile.bio
        self.websiteLinks = profile.website_links
        self.primaryMusicPlatformID = nil // Profile doesn't have this
        
        if let createdAtString = profile.created_at {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: createdAtString) {
                self.createdAt = date
            } else if let date = ISO8601DateFormatter().date(from: createdAtString) {
                self.createdAt = date
            }
            else {
                self.createdAt = Date() // Fallback
            }
        } else {
            self.createdAt = Date() // Fallback
        }
    }
    
    public init(id: String, email: String?) {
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