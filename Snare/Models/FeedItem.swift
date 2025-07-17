import Foundation

enum FeedItem: Identifiable, Equatable {
    case listening(ListeningHistory)  // Only intentional shares now
    case review(UserFavorite, Profile)
    case discovery(Discovery, Profile)
    
    var id: String {
        switch self {
        case .listening(let history):
            return history.id.uuidString
        case .review(let favorite, _):
            return favorite.id.uuidString
        case .discovery(let discovery, _):
            return discovery.id.uuidString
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
        }
    }
    
    static func == (lhs: FeedItem, rhs: FeedItem) -> Bool {
        lhs.id == rhs.id
    }
} 
