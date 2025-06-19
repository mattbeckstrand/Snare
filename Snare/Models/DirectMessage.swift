import Foundation

struct DirectMessage: Identifiable, Codable {
    let id: String
    let conversationId: String
    let senderId: String
    let content: String
    let timestamp: Date
    let isRead: Bool
} 