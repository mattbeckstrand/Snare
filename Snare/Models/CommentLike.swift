import Foundation

struct CommentLike: Codable, Identifiable {
    let id: UUID
    let user_id: UUID
    let comment_id: UUID
    let created_at: Date
    
    init(user_id: UUID, comment_id: UUID) {
        self.id = UUID()
        self.user_id = user_id
        self.comment_id = comment_id
        self.created_at = Date()
    }
    
    enum CodingKeys: String, CodingKey {
        case id
        case user_id
        case comment_id
        case created_at
    }
} 