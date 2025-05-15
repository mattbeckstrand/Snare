import Foundation

struct DirectMessage: Identifiable, Codable {
    let id: String
    let conversationId: String
    let senderId: String
    let content: String
    let timestamp: Date
    let isRead: Bool
    var sender: User?
    
    enum CodingKeys: String, CodingKey {
        case id
        case conversationId = "conversation_id"
        case senderId = "sender_id"
        case content
        case timestamp
        case isRead = "is_read"
        case sender
    }
} 