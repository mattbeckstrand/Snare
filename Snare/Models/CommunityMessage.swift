import Foundation

struct CommunityMessage: Identifiable, Codable {
    let id: String
    let userId: String
    let communityId: String
    let content: String
    let timestamp: Date
    var user: User?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case communityId = "community_id"
        case content
        case timestamp
        case user
    }
} 