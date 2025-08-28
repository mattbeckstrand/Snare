import Foundation

struct SongRating: Identifiable, Codable {
    let id: UUID
    let userId: String
    let songId: UUID
    let rating: RatingType
    let timestamp: Date
    let context: RatingContext
    
    enum RatingType: String, Codable {
        case thumbsUp = "thumbs_up"
        case thumbsDown = "thumbs_down"
        case neutral = "neutral"
    }
    
    struct RatingContext: Codable {
        let timeOfDay: String
        let dayOfWeek: String
        let sessionId: String
        let previousRating: RatingType?
        let listenDuration: TimeInterval?
        let source: String
    }
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case songId = "song_id"
        case rating
        case timestamp
        case context
    }
}


