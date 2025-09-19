import Foundation

// MARK: - Scenario Models

struct Scenario: Identifiable, Codable {
    let id: UUID
    let title: String
    let description: String
    let createdAt: Date
    let expiresAt: Date
    let isActive: Bool
    // New: user-owned scenario fields
    let type: ScenarioType?
    let ownerId: String?
    let visibility: ScenarioVisibility?
    let winnerSubmissionId: UUID?
    
    enum CodingKeys: String, CodingKey {
        case id
        case title
        case description
        case createdAt = "created_at"
        case expiresAt = "expires_at"
        case isActive = "is_active"
        case type
        case ownerId = "owner_id"
        case visibility
        case winnerSubmissionId = "winner_submission_id"
    }
}

struct ScenarioSubmission: Identifiable, Codable {
    let id: UUID
    let scenarioId: UUID
    let userId: String
    let songId: UUID
    let createdAt: Date
    
    // Relationships (optional for joined queries)
    var user: Profile?
    var song: Song?
    
    enum CodingKeys: String, CodingKey {
        case id
        case scenarioId = "scenario_id"
        case userId = "user_id"
        case songId = "song_id"
        case createdAt = "created_at"
        case user
        case song
    }
}

struct ScenarioVote: Identifiable, Codable {
    let id: UUID
    let scenarioId: UUID
    let userId: String
    let submissionId: UUID
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case scenarioId = "scenario_id"
        case userId = "user_id"
        case submissionId = "submission_id"
        case createdAt = "created_at"
    }
}

struct ScenarioPlaylist: Identifiable, Codable {
    let id: UUID
    let scenarioId: UUID
    let title: String
    let songIds: [String] // JSON array of song IDs in ranking order
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case scenarioId = "scenario_id"
        case title
        case songIds = "song_ids"
        case createdAt = "created_at"
    }
}

// MARK: - Insert Structs for Database Operations

struct ScenarioInsert: Codable {
    let id: String
    let title: String
    let description: String
    let created_at: String
    let expires_at: String
    let is_active: Bool
}

struct ScenarioSubmissionInsert: Codable {
    let id: String
    let scenario_id: String
    let user_id: String
    let song_id: String
    let created_at: String
}

struct ScenarioVoteInsert: Codable {
    let id: String
    let scenario_id: String
    let user_id: String
    let submission_id: String
    let created_at: String
}

struct ScenarioPlaylistInsert: Codable {
    let id: String
    let scenario_id: String
    let title: String
    let song_ids: [String]
    let created_at: String
}

// MARK: - View Models for UI

struct ScenarioWithStats: Codable {
    let scenario: Scenario
    let submissionCount: Int
    let userHasSubmitted: Bool
    let userSubmission: ScenarioSubmission?
    let timeRemaining: TimeInterval
    
    var isExpired: Bool {
        Date() > scenario.expiresAt
    }
    
    var canSubmit: Bool {
        !isExpired && !userHasSubmitted
    }
    
    var canVote: Bool {
        !isExpired && userHasSubmitted
    }
}

struct ScenarioResults {
    let scenario: Scenario
    let rankedSubmissions: [RankedSubmission]
    let totalVotes: Int
    let userRank: Int? // User's submission rank (1-based)
    let playlist: ScenarioPlaylist?
}

struct RankedSubmission {
    let submission: ScenarioSubmission
    let voteCount: Int
    let rank: Int // 1-based ranking
    let percentage: Double // Percentage of total votes
}

// MARK: - Enums

enum ScenarioType: String, Codable {
    case system
    case user
}

enum ScenarioVisibility: String, Codable {
    case `public`
    case friends
}


