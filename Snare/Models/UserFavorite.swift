import Foundation

struct UserFavorite: Identifiable, Codable, Equatable, Hashable {
    let id: String
    let userId: String
    let itemType: String
    let itemId: String
    let displayOrder: Int
    let createdAt: Date
    let itemMetadata: String?
    let title: String?
    let artist: String?
    let album: String?
    let review: String?
    let rating: Double?
    // Relationships (optional)
    var user: Profile?
    var song: Song?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case itemType = "item_type"
        case itemId = "item_id"
        case displayOrder = "display_order"
        case createdAt = "created_at"
        case itemMetadata = "item_metadata"
        case title
        case artist
        case album
        case review
        case rating
        case user
        case song
    }
    
    static func == (lhs: UserFavorite, rhs: UserFavorite) -> Bool {
        lhs.id == rhs.id
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
} 