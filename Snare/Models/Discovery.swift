import Foundation

struct Discovery: Identifiable, Codable {
    let id: String
    let userId: String
    let itemType: String
    let itemId: String
    let title: String?
    let artist: String?
    let album: String?
    let message: String?
    let metadata: String?
    let createdAt: Date
    var user: Profile? // For joined queries

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case itemType = "item_type"
        case itemId = "item_id"
        case title, artist, album, message, metadata
        case createdAt = "created_at"
        case user
    }
} 