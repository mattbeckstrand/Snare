import SwiftUI

/// All push-navigable destinations in the app.
enum SnareDestination: Hashable {
    case songDetail(Song)
    case albumDetail(Album)
    case artistDetail(String)
    case reviewDetail(UserFavorite)
    case discoveryDetail(Discovery)
    case userProfile(UUID)
    case commentDetail(reviewId: String)
    case discoveryCommentDetail(discoveryId: String)
    case followList(userId: UUID, type: FollowListType)
}

enum FollowListType: Hashable {
    case followers
    case following
}

/// Manages a NavigationPath for one tab's navigation stack.
/// Each tab should own its own SnareRouter instance.
@MainActor
final class SnareRouter: ObservableObject {
    @Published var path = NavigationPath()

    func push(_ destination: SnareDestination) {
        path.append(destination)
    }

    func pop() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }

    func popToRoot() {
        path = NavigationPath()
    }
}
