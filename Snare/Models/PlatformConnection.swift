import Foundation

struct PlatformConnection: Identifiable, Codable {
    let id: UUID
    let userId: UUID
    let platformId: UUID
    let accessToken: String
    let refreshToken: String?
    let tokenExpiresAt: Date?
    var isActive: Bool
    let status: String
    let createdAt: Date
    let updatedAt: Date
    
    // Relationship
    var platform: MusicPlatform?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case platformId = "platform_id"
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case tokenExpiresAt = "token_expires_at"
        case isActive = "is_active"
        case status
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case platform = "music_platforms"
    }
} 