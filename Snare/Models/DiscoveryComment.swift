import Foundation

struct DiscoveryComment: Codable, Identifiable {
    let id: UUID
    let discoveryId: String // references Discovery.id (UUID string)
    let authorId: UUID
    let content: String
    let createdAt: Date
    let parentId: UUID?
    let editedAt: Date? = nil
    // Optional relationship data
    var author: Profile?
    var mentionedUsers: [Profile]?
    
    enum CodingKeys: String, CodingKey {
        case id, content, author
        case discoveryId = "discovery_id"
        case authorId = "author_id"
        case createdAt = "created_at"
        case parentId = "parent_id"
        case mentionedUsers = "mentioned_users"
        case editedAt = "edited_at"
    }
}

struct DiscoveryCommentInsert: Encodable {
    let discovery_id: String
    let author_id: String
    let content: String
    let parent_id: String?
} 