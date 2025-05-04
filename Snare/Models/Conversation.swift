import Foundation

struct Conversation: Identifiable, Codable, Hashable {
    let id: String
    let participantIDs: [String]
    let lastMessageID: String?
    let updatedAt: Date
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case participantIDs = "participant_ids"
        case lastMessageID = "last_message_id"
        case updatedAt = "updated_at"
        case createdAt = "created_at"
    }
} 