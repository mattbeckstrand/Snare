import Foundation

enum FeedItem: Identifiable, Equatable {
    case listening(ListeningHistory)  // Only intentional shares now
    case review(UserFavorite, Profile)
    
    var id: String {
        switch self {
        case .listening(let history):
            return history.id.uuidString
        case .review(let favorite, _):
            return favorite.id
        }
    }
    
    var timestamp: Date {
        switch self {
        case .listening(let activity):
            return activity.timestamp
        case .review(let favorite, _):
            return favorite.createdAt
        }
    }
    
    var userId: String {
        switch self {
        case .listening(let history):
            return history.userId.uuidString
        case .review(let favorite, _):
            return favorite.userId
        }
    }
    
    var user: Profile? {
        switch self {
        case .listening(let history):
            return history.user
        case .review(_, let profile):
            return profile
        }
    }
    
    static func == (lhs: FeedItem, rhs: FeedItem) -> Bool {
        lhs.id == rhs.id
    }
} 
