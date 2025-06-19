import Foundation

struct Conversation: Identifiable, Codable {
    let id: String
    let participantIds: [String]
    let updatedAt: Date
    // Add other fields as needed
} 