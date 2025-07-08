import Foundation
import SwiftUI

enum ShareType: String, CaseIterable, Codable {
    case routine = "routine"           // Auto-tracked listening
    case discovery = "discovery"       // "Just discovered this!"
    case recommendation = "recommendation" // "You should hear this"
    case favorite = "favorite"         // "This is amazing"
    
    var icon: String {
        switch self {
        case .discovery: return "sparkles"
        case .recommendation: return "hand.thumbsup.fill"
        case .favorite: return "heart.fill"
        case .routine: return "headphones"
        }
    }
}

extension ShareType {
    var displayName: String {
        switch self {
        case .routine: return "Routine"
        case .discovery: return "Discovery"
        case .recommendation: return "Recommendation"
        case .favorite: return "Favorite"
        }
    }

    var color: Color {
        switch self {
        case .routine: return .gray
        case .discovery: return .blue
        case .recommendation: return .green
        case .favorite: return .pink
        }
    }
}

struct ListeningHistory: Identifiable, Codable {
    let id: UUID
    let userId: UUID
    let songId: UUID
    let platformId: UUID?
    let timestamp: Date
    let durationSeconds: Int?
    let importedAt: Date?
    let source: String
    let externalReference: String?
    let shareType: ShareType
    let shareMessage: String?
    let isPromoted: Bool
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
        case shareType = "share_type"
        case shareMessage = "share_message"
        case isPromoted = "is_promoted"
        case user
        case song
        case platform
    }
} 

// Database record version for Supabase operations
struct ListeningHistoryRecord: Codable {
    let id: UUID
    let userId: UUID
    let songId: UUID
    let platformId: UUID?
    let timestamp: Date
    let durationSeconds: Int?
    let importedAt: Date?
    let source: String
    let externalReference: String?
    let shareType: String
    let shareMessage: String?
    let isPromoted: Bool
    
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
        case shareType = "share_type"
        case shareMessage = "share_message"
        case isPromoted = "is_promoted"
    }
} 