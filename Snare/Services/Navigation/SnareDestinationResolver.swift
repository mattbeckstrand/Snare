import SwiftUI

/// Shared view builder that resolves a SnareDestination to its corresponding view.
/// Applied via `.navigationDestination(for: SnareDestination.self)` on each tab's NavigationStack.
struct SnareDestinationResolver: View {
    let destination: SnareDestination
    @EnvironmentObject var authViewModel: AuthViewModel

    var body: some View {
        switch destination {
        case .songDetail(let song):
            NewSongDetailView(song: song)
                .environmentObject(authViewModel)
        case .albumDetail(let album):
            AlbumDetailView(album: album)
                .environmentObject(authViewModel)
        case .artistDetail(let name):
            ArtistDetailView(artistName: name)
                .environmentObject(authViewModel)
        case .reviewDetail(let review):
            ReviewDetailView(favorite: review, profile: review.user, autoFocus: false, targetCommentId: nil)
                .environmentObject(authViewModel)
        case .discoveryDetail(let discovery):
            DiscoveryDetailView(discovery: discovery, profile: discovery.user, targetCommentId: nil)
                .environmentObject(authViewModel)
        case .userProfile(let userId):
            UserProfileView(userID: userId, showCustomNavBar: false)
                .environmentObject(authViewModel)
        case .commentDetail(let reviewId):
            // Navigate to the review with comment focus; detail views handle comment scrolling
            EmptyView() // Will be handled by loading the review first
        case .discoveryCommentDetail(let discoveryId):
            EmptyView() // Will be handled by loading the discovery first
        case .followList(let userId, let type):
            // Follow list views will be wired in Phase 3C/3D
            EmptyView()
        }
    }
}
