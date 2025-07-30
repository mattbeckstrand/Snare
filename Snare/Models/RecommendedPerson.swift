import Foundation

// MARK: - Recommended Person Model
struct RecommendedPerson: Identifiable, Codable {
    let id = UUID()
    let profile: Profile
    let context: RecommendationContext
    let contextDetails: String
    
    enum CodingKeys: String, CodingKey {
        case profile, context, contextDetails
    }
}

// MARK: - Recommendation Context
enum RecommendationContext: String, Codable, CaseIterable {
    case popularCurator = "popular_curator"
    case mutualFriends = "mutual_friends"
    case recentlyActive = "recently_active"
    case similarTaste = "similar_taste"
    
    var displayText: String {
        switch self {
        case .popularCurator:
            return "Popular curator"
        case .mutualFriends:
            return "Mutual friends"
        case .recentlyActive:
            return "Recently active"
        case .similarTaste:
            return "Similar taste"
        }
    }
    
    var icon: String {
        switch self {
        case .popularCurator:
            return "star.fill"
        case .mutualFriends:
            return "person.2.fill"
        case .recentlyActive:
            return "clock.fill"
        case .similarTaste:
            return "music.note"
        }
    }
}