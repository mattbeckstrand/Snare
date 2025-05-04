import Foundation

struct UserFavorite: Identifiable, Codable {
    let id: UUID
    let userId: UUID
    let itemType: String
    let itemId: UUID
    let displayOrder: Int
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case itemType = "item_type"
        case itemId = "item_id"
        case displayOrder = "display_order"
        case createdAt = "created_at"
    }
} 