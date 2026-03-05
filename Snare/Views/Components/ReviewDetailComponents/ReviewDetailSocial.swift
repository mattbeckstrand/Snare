import SwiftUI

// MARK: - Review Detail Social (extracted from ReviewDetailView)

extension ReviewDetailView {

    var socialActionsBar: some View {
        HStack(spacing: 0) {
            actionButton(systemName: "message", count: commentCount) {
                isInputFocused = true
            }
            Spacer()
            actionButton(systemName: "arrow.triangle.2.circlepath", count: repostCount, isLiked: isReposted, action: toggleRepost, toggledColor: .blue)
            Spacer()
            actionButton(systemName: "heart", count: likeCount, isLiked: isLiked, action: toggleLike)
            Spacer()
            actionButton(systemName: "square.and.arrow.up", count: 0) {
                showShareSheet = true
            }
        }
        .font(.system(size: 14))
        .foregroundColor(.secondary)
    }

    func actionButton(systemName: String, count: Int, isLiked: Bool = false, action: @escaping () -> Void, toggledColor: Color = .red) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: getIconName(systemName: systemName, isLiked: isLiked))
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(isLiked ? toggledColor : .secondary)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(isLiked ? toggledColor : .secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.clear, lineWidth: 1)
                    )
            )
            .contentShape(Rectangle())
            .scaleEffect(1.0)
            .animation(.snareMicroInteraction, value: isLiked)
        }
        .buttonStyle(PlainButtonStyle())
        .onHover { isHovered in
            // Optional: Add hover effect for macOS
        }
    }

    func getIconName(systemName: String, isLiked: Bool) -> String {
        switch systemName {
        case "heart":
            return isLiked ? "heart.fill" : "heart"
        case "arrow.triangle.2.circlepath":
            return "arrow.triangle.2.circlepath"
        default:
            return systemName + (isLiked ? ".fill" : "")
        }
    }

    var socialBar: some View {
        HStack(spacing: 24) {
            likeButton
            commentButton
            actionButton(systemName: "square.and.arrow.up", count: 0) {
                showShareSheet = true
            }
        }
        .font(.system(size: 18, weight: .medium))
        .foregroundColor(.primary)
    }

    // MARK: - Social Buttons
    var likeButton: some View {
        Button(action: toggleLike) {
            HStack(spacing: 4) {
                if isLoadingLike {
                    ProgressView().scaleEffect(0.6)
                } else {
                    Image(systemName: isLiked ? "heart.fill" : "heart")
                        .foregroundColor(isLiked ? .red : .primary)
                }
                if likeCount > 0 {
                    Text("\(likeCount)").font(.subheadline)
                }
            }
        }
    }

    var commentButton: some View {
        Button(action: { isInputFocused = true }) {
            HStack(spacing: 4) {
                Image(systemName: "message")
                if commentCount > 0 {
                    Text("\(commentCount)").font(.subheadline)
                }
            }
        }
    }

    // MARK: - Social helpers
    func loadSocialData() {
        Task {
            await loadLikeStatus()
            await loadLikeCount()
            await loadCommentCount()
            await loadRepostStatus()
            await loadRepostCount()
        }
    }

    func loadLikeStatus() async {
        do {
            let liked = try await (isDiscovery ? DiscoveryService.shared.hasLikedDiscovery(favorite.id.uuidString) : supabaseService.hasLikedReview(favorite.id.uuidString))
            await MainActor.run { isLiked = liked }
        } catch {
        }
    }

    func loadLikeCount() async {
        do {
            let count = try await (isDiscovery ? DiscoveryService.shared.getLikeCount(for: favorite.id.uuidString) : supabaseService.getLikeCount(for: favorite.id.uuidString))
            await MainActor.run { likeCount = count }
        } catch {
        }
    }

    func loadCommentCount() async {
        do {
            if isDiscovery {
                let count = try await discoveryCommentService.getCommentCount(for: favorite.id.uuidString)
                await MainActor.run {
                    commentCount = count
                    // Update social state manager
                    socialStateManager.updateDiscoveryCommentCount(for: favorite.id.uuidString, commentCount: count)
                }
            } else {
                let count = try await reviewCommentService.getCommentCount(for: favorite.id.uuidString)
                await MainActor.run {
                    commentCount = count
                    // Update social state manager
                    socialStateManager.updateReviewCommentCount(for: favorite.id.uuidString, commentCount: count)
                }
            }
        } catch {
        }
    }

    func loadRepostStatus() async {
        do {
            let reposted = try await RepostService.shared.hasReposted(contentType: .review, contentId: favorite.id)
            await MainActor.run { isReposted = reposted }
        } catch {
        }
    }

    func loadRepostCount() async {
        do {
            let count = try await RepostService.shared.getRepostCount(contentType: .review, contentId: favorite.id)
            await MainActor.run { repostCount = count }
        } catch {
        }
    }

    func toggleRepost() {
        guard !isLoadingRepost else { return }
        isLoadingRepost = true

        let wasReposted = isReposted

        // Optimistic UI update
        isReposted.toggle()
        repostCount += isReposted ? 1 : -1

        Task {
            do {
                if wasReposted {
                    try await RepostService.shared.deleteRepost(contentType: .review, contentId: favorite.id)
                } else {
                    try await RepostService.shared.createRepost(contentType: .review, contentId: favorite.id)
                }

                // Refresh data after operation
                await loadRepostStatus()
                await loadRepostCount()

                await MainActor.run { isLoadingRepost = false }

                // Update social state manager
                await MainActor.run {
                    if isDiscovery {
                        socialStateManager.updateDiscoveryRepostState(
                            for: favorite.id.uuidString,
                            isReposted: isReposted,
                            repostCount: repostCount
                        )
                    } else {
                        socialStateManager.updateReviewRepostState(
                            for: favorite.id.uuidString,
                            isReposted: isReposted,
                            repostCount: repostCount
                        )
                    }
                }
            } catch {
                // Revert on error
                await MainActor.run {
                    isReposted = wasReposted
                    repostCount += wasReposted ? 1 : -1
                    isLoadingRepost = false
                }
            }
        }
    }

    func toggleLike() {
        guard !isLoadingLike else { return }
        isLoadingLike = true
        let wasLiked = isLiked

        // Optimistic UI update
        isLiked.toggle()
        likeCount += isLiked ? 1 : -1

        Task {
            do {
                if wasLiked {
                    if isDiscovery {
                        try await DiscoveryService.shared.unlikeDiscovery(favorite.id.uuidString)
                    } else {
                        try await supabaseService.unlikeReview(favorite.id.uuidString)
                    }
                } else {
                    if isDiscovery {
                        try await DiscoveryService.shared.likeDiscovery(favorite.id.uuidString)
                    } else {
                        try await supabaseService.likeReview(favorite.id.uuidString)
                    }
                }
                await loadLikeStatus()
                await loadLikeCount()
                await MainActor.run { isLoadingLike = false }

                // Update social state manager
                await MainActor.run {
                    if isDiscovery {
                        socialStateManager.updateDiscoveryLikeState(
                            for: favorite.id.uuidString,
                            isLiked: isLiked,
                            likeCount: likeCount
                        )
                    } else {
                        socialStateManager.updateReviewLikeState(
                            for: favorite.id.uuidString,
                            isLiked: isLiked,
                            likeCount: likeCount
                        )
                    }
                }
            } catch {
                // Revert on error
                await MainActor.run {
                    isLiked = wasLiked
                    likeCount += wasLiked ? 1 : -1
                    isLoadingLike = false
                }
            }
        }
    }
}
