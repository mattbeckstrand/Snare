import Foundation

enum FeedItem: Identifiable {
    case listening(ListeningHistory)
    case review(UserFavorite, Profile)
    
    var id: String {
        switch self {
        case .listening(let history):
            return "listening_\(history.id)"
        case .review(let favorite, _):
            return "review_\(favorite.id)"
        }
    }
    
    var timestamp: Date {
        switch self {
        case .listening(let history):
            return history.timestamp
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
} 