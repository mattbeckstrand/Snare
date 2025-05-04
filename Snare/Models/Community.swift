import Foundation

enum CommunityType: String, Codable, CaseIterable, Hashable {
    case artist
    case album
    case genre
    case custom
}

enum CommunityFilter: String, Codable, CaseIterable, Hashable {
    case all
    case artist
    case album
    case genre
    case custom
}

struct Community: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let description: String
    let imageUrl: String?
    let memberCount: Int
    let type: CommunityType
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case description
        case imageUrl = "image_url"
        case memberCount = "member_count"
        case type
        case createdAt = "created_at"
    }
} 