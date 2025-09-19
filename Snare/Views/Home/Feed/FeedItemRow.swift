import SwiftUI

struct FeedItemRow: View {
    let activity: FeedItem
    var onUserTapped: ((String) -> Void)? = nil
    var onCardTapped: (() -> Void)? = nil
    var onAlbumArtTapped: (() -> Void)? = nil
    var onCommentTapped: (() -> Void)? = nil
    var onDeleteReview: ((UserFavorite) -> Void)? = nil
    var onDeleteDiscovery: ((Discovery) -> Void)? = nil
    var onViewScenarioResults: ((Scenario) -> Void)? = nil

    var body: some View {
        switch activity {
        case .listening:
            EmptyView()
        case .review(let review, let profile):
            FeedReviewCard(
                favorite: review,
                profile: profile,
                onUserTapped: { onUserTapped?(profile.id) },
                onCardTapped: { onCardTapped?() },
                onAlbumArtTapped: { onAlbumArtTapped?() },
                onCommentTapped: { onCommentTapped?() },
                onDelete: { if let onDeleteReview { onDeleteReview(review) } }
            )
            .buttonStyle(PlainButtonStyle())
        case .discovery(let discovery, let profile):
            FeedDiscoveryCompactCard(
                discovery: discovery,
                profile: profile,
                onUserTapped: { onUserTapped?(profile.id) },
                onCardTapped: { onCardTapped?() },
                onAlbumArtTapped: { onAlbumArtTapped?() },
                onDelete: { if let onDeleteDiscovery { onDeleteDiscovery(discovery) } }
            )
        case .scenario(let scenarioWithStats):
            ScenarioCard(
                scenarioWithStats: scenarioWithStats,
                onViewResults: { sc in onViewScenarioResults?(sc) },
                onOwnerTapped: { ownerId in onUserTapped?(ownerId) }
            )
        case .repost(let repost):
            switch repost.contentType {
            case .review:
                if let review = repost.content, let origProfile = review.user {
                    FeedReviewCard(
                        favorite: review,
                        profile: origProfile,
                        onUserTapped: { onUserTapped?(origProfile.id) },
                        onCardTapped: { onCardTapped?() },
                        onAlbumArtTapped: { onAlbumArtTapped?() },
                        onDelete: { if let onDeleteReview { onDeleteReview(review) } },
                        reposter: repost.user
                    )
                    .buttonStyle(PlainButtonStyle())
                }
            case .discovery:
                if let disc = repost.discovery, let origProfile = disc.user {
                    FeedDiscoveryCompactCard(
                        discovery: disc,
                        profile: origProfile,
                        onUserTapped: { onUserTapped?(origProfile.id) },
                        onCardTapped: { onCardTapped?() },
                        onAlbumArtTapped: { onAlbumArtTapped?() },
                        onDelete: { if let onDeleteDiscovery { onDeleteDiscovery(disc) } },
                        reposter: repost.user
                    )
                }
            case .comment:
                EmptyView()
            }
        }
    }
}


