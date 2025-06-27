import Foundation

struct ListeningHistory: Identifiable, Codable {
    let id: String
    let userId: String
    let songId: String
    let platformId: String?
    let timestamp: Date
    let durationSeconds: Int?
    let importedAt: Date?
    let source: String
    let externalReference: String?
    // Relationships (optional)
    var user: Profile?
    var song: Song?
    var platform: MusicPlatform?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case songId = "song_id"
        case platformId = "platform_id"
        case timestamp
        case durationSeconds = "duration_seconds"
        case importedAt = "imported_at"
        case source
        case externalReference = "external_reference"
        case user
        case song
        case platform
    }
} 