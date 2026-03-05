import Foundation
import Combine

/// Shared social-state management for discovery feed cards.
/// Both FeedDiscoveryCard and FeedDiscoveryCompactCard use this to avoid
/// duplicating like/repost/comment logic.
@MainActor
final class DiscoverySocialViewModel: ObservableObject {
    let discovery: Discovery

    @Published var isLiked = false
    @Published var likeCount = 0
    @Published var commentCount = 0
    @Published var isLoadingLike = false

    @Published var isReposted = false
    @Published var repostCount = 0
    @Published var isLoadingRepost = false

    private let discoveryService = DiscoveryService.shared
    private let discoveryCommentService = DiscoveryCommentService.shared
    private let socialStateManager = SocialStateManager.shared
    private var cancellable: AnyCancellable?

    var discoveryIdString: String { discovery.id.uuidString }

    var isCurrentUserCreator: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id else { return false }
        return discovery.userId.lowercased() == currentUserId.uuidString.lowercased()
    }

    init(discovery: Discovery) {
        self.discovery = discovery
        cancellable = socialStateManager
            .discoveryStatePublisher(for: discoveryIdString)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.isLiked = state.isLiked
                self?.likeCount = state.likeCount
                self?.isReposted = state.isReposted
                self?.repostCount = state.repostCount
                self?.commentCount = state.commentCount
            }
    }

    // MARK: - Load

    func loadSocialData() async {
        await loadLikeStatus()
        await loadLikeCount()
        await loadCommentCount()
        await loadRepostStatus()
        await loadRepostCount()
    }

    // MARK: - Toggle Like

    func toggleLike() {
        guard !isLoadingLike else { return }
        isLoadingLike = true

        let wasLiked = isLiked
        isLiked.toggle()
        likeCount += isLiked ? 1 : -1

        socialStateManager.updateDiscoveryLikeState(
            for: discoveryIdString, isLiked: isLiked, likeCount: likeCount
        )

        Task {
            do {
                if wasLiked {
                    try await discoveryService.unlikeDiscovery(discoveryIdString)
                } else {
                    try await discoveryService.likeDiscovery(discoveryIdString)
                }
                await loadLikeStatus()
                await loadLikeCount()
                isLoadingLike = false
            } catch {
                isLiked = wasLiked
                likeCount += wasLiked ? 1 : -1
                isLoadingLike = false
                socialStateManager.updateDiscoveryLikeState(
                    for: discoveryIdString, isLiked: wasLiked, likeCount: likeCount
                )
            }
        }
    }

    // MARK: - Toggle Repost

    func toggleRepost() {
        guard !isLoadingRepost else { return }
        isLoadingRepost = true

        let wasReposted = isReposted
        isReposted.toggle()
        repostCount += isReposted ? 1 : -1

        socialStateManager.updateDiscoveryRepostState(
            for: discoveryIdString, isReposted: isReposted, repostCount: repostCount
        )

        Task {
            do {
                if wasReposted {
                    try await RepostService.shared.deleteRepost(contentType: .discovery, contentId: discovery.id)
                } else {
                    try await RepostService.shared.createRepost(contentType: .discovery, contentId: discovery.id)
                }
                await loadRepostStatus()
                await loadRepostCount()
                isLoadingRepost = false
            } catch {
                isReposted = wasReposted
                repostCount += wasReposted ? 1 : -1
                isLoadingRepost = false
                socialStateManager.updateDiscoveryRepostState(
                    for: discoveryIdString, isReposted: wasReposted, repostCount: repostCount
                )
            }
        }
    }

    // MARK: - Private Loaders

    private func loadLikeStatus() async {
        do {
            let liked = try await discoveryService.hasLikedDiscovery(discoveryIdString)
            isLiked = liked
            socialStateManager.updateDiscoveryLikeState(
                for: discoveryIdString, isLiked: liked, likeCount: likeCount
            )
        } catch {
            print("[DiscoverySocialVM] loadLikeStatus error: \(error)")
        }
    }

    private func loadLikeCount() async {
        do {
            let count = try await discoveryService.getLikeCount(for: discoveryIdString)
            likeCount = count
            socialStateManager.updateDiscoveryLikeState(
                for: discoveryIdString, isLiked: isLiked, likeCount: count
            )
        } catch {
            print("[DiscoverySocialVM] loadLikeCount error: \(error)")
        }
    }

    private func loadCommentCount() async {
        do {
            let count = try await discoveryCommentService.getCommentCount(for: discoveryIdString)
            commentCount = count
            socialStateManager.updateDiscoveryCommentCount(for: discoveryIdString, commentCount: count)
        } catch {
            print("[DiscoverySocialVM] loadCommentCount error: \(error)")
        }
    }

    private func loadRepostStatus() async {
        do {
            let reposted = try await RepostService.shared.hasReposted(contentType: .discovery, contentId: discovery.id)
            isReposted = reposted
            socialStateManager.updateDiscoveryRepostState(
                for: discoveryIdString, isReposted: reposted, repostCount: repostCount
            )
        } catch {
            print("[DiscoverySocialVM] loadRepostStatus error: \(error)")
        }
    }

    private func loadRepostCount() async {
        do {
            let count = try await RepostService.shared.getRepostCount(contentType: .discovery, contentId: discovery.id)
            repostCount = count
            socialStateManager.updateDiscoveryRepostState(
                for: discoveryIdString, isReposted: isReposted, repostCount: count
            )
        } catch {
            print("[DiscoverySocialVM] loadRepostCount error: \(error)")
        }
    }
}
