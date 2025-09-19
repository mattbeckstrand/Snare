import Foundation

enum FeedItem: Identifiable, Equatable, Codable {
    case listening(ListeningHistory)  // Only intentional shares now
    case review(UserFavorite, Profile)
    case discovery(Discovery, Profile)
    case repost(Repost)
    case scenario(ScenarioWithStats)
    
    var id: String {
        switch self {
        case .listening(let history):
            return history.id.uuidString
        case .review(let favorite, _):
            return favorite.id.uuidString
        case .discovery(let discovery, _):
            return discovery.id.uuidString
        case .repost(let repost):
            return repost.id.uuidString
        case .scenario(let scenarioWithStats):
            return scenarioWithStats.scenario.id.uuidString
        }
    }
    
    var timestamp: Date {
        switch self {
        case .listening(let activity):
            return activity.timestamp
        case .review(let favorite, _):
            return favorite.createdAt
        case .discovery(let discovery, _):
            return discovery.createdAt
        case .repost(let repost):
            return repost.createdAt
        case .scenario(let scenarioWithStats):
            return scenarioWithStats.scenario.createdAt
        }
    }
    
    var userId: String {
        switch self {
        case .listening(let history):
            return history.userId.uuidString
        case .review(let favorite, _):
            return favorite.userId
        case .discovery(let discovery, _):
            return discovery.userId
        case .repost(let repost):
            return repost.userId.uuidString
        case .scenario(let scenarioWithStats):
            return scenarioWithStats.scenario.ownerId ?? ""
        }
    }
    
    var user: Profile? {
        switch self {
        case .listening(let history):
            return history.user
        case .review(_, let profile):
            return profile
        case .discovery(_, let profile):
            return profile
        case .repost(let repost):
            return repost.user
        case .scenario:
            return nil
        }
    }
    
    static func == (lhs: FeedItem, rhs: FeedItem) -> Bool {
        lhs.id == rhs.id
    }
} 
