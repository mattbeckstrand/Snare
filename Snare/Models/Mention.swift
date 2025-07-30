import Foundation

// MARK: - Mention Model
struct Mention: Codable, Identifiable {
    let id: UUID
    let mentionedUserId: UUID
    let mentioningUserId: UUID
    let contentType: String
    let contentId: UUID
    let createdAt: Date
    // Optional relationship data
    var mentionedUser: Profile?
    
    enum CodingKeys: String, CodingKey {
        case id
        case mentionedUserId = "mentioned_user_id"
        case mentioningUserId = "mentioning_user_id"
        case contentType = "content_type"
        case contentId = "content_id"
        case createdAt = "created_at"
        case mentionedUser = "mentioned_user"
    }
}

// MARK: - Mention Insert Model
struct MentionInsert: Encodable {
    let mentioned_user_id: String
    let mentioning_user_id: String
    let content_type: String
    let content_id: String
}

// MARK: - Content Types
extension Mention {
    enum ContentType: String, CaseIterable {
        case reviewComment = "review_comment"
        case discoveryComment = "discovery_comment"
        case review = "review"
    }
}