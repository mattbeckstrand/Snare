import Foundation

enum ListeningSource: String, Codable {
    case manual
    case spotify
    case appleMusic = "apple_music"
    case imported
}

struct ListeningHistory: Identifiable, Codable {
    let id: UUID
    let userId: UUID
    let songId: UUID
    let platformId: UUID?
    let timestamp: Date
    let durationSeconds: Int?
    let source: ListeningSource
    let externalReference: String?
    
    // Relationships
    var user: User?
    var song: Song?
    var platform: MusicPlatform?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case songId = "song_id"
        case platformId = "platform_id"
        case timestamp
        case durationSeconds = "duration_seconds"
        case source
        case externalReference = "external_reference"
        case user
        case song
        case platform
    }
} 