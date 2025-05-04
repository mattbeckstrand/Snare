import Foundation

struct MusicPlatform: Identifiable, Codable {
    let id: UUID
    let name: String
    let iconUrl: String?
    let apiIdentifier: String
    let isActive: Bool
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case iconUrl = "icon_url"
        case apiIdentifier = "api_identifier"
        case isActive = "is_active"
        case createdAt = "created_at"
    }
    
    static let spotify = MusicPlatform(
        id: UUID(),
        name: "Spotify",
        iconUrl: nil,
        apiIdentifier: "spotify",
        isActive: true,
        createdAt: Date()
    )
    
    static let appleMusic = MusicPlatform(
        id: UUID(),
        name: "Apple Music",
        iconUrl: nil,
        apiIdentifier: "apple_music",
        isActive: true,
        createdAt: Date()
    )
} 