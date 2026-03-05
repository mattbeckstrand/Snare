import SwiftUI

// MARK: - Review Detail Comments (extracted from ReviewDetailView)

extension ReviewDetailView {

    var repliesHeader: some View {
        Text("Most relevant replies")
            .appTextStyle(.secondary)
            .foregroundColor(.primary)
            .padding(.vertical, 8)
    }

    // MARK: - Replies Section
    var repliesSection: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if isDiscovery {
                ForEach(discoveryComments) { comment in
                    TwitterCommentRow(
                        parent: .discovery(id: favorite.id.uuidString),
                        comment: comment,
                        onReply: {
                            commentToReplyInSheet = IdentifiableComment(comment)
                        },
                        onDelete: {
                            // Immediately remove comment from UI for instant feedback
                            if let index = discoveryComments.firstIndex(where: { $0.id == comment.id }) {
                                discoveryComments.remove(at: index)
                                commentCount = max(0, commentCount - 1)
                                // Update social state manager
                                socialStateManager.updateDiscoveryCommentCount(for: favorite.id.uuidString, commentCount: commentCount)
                            }
                            // Force refresh from server to ensure consistency
                            Task {
                                await forceRefreshComments()
                            }
                        }
                    )
                    .padding(.vertical, 8)
                    Divider()
                }
            } else {
                ForEach(comments) { comment in
                    TwitterCommentRow(
                        parent: .review(id: favorite.id.uuidString),
                        comment: comment,
                        onReply: {
                            commentToReplyInSheet = IdentifiableComment(comment)
                        },
                        onDelete: {
                            // Immediately remove comment from UI for instant feedback
                            if let index = comments.firstIndex(where: { $0.id == comment.id }) {
                                comments.remove(at: index)
                                commentCount = max(0, commentCount - 1)
                                // Update social state manager
                                socialStateManager.updateReviewCommentCount(for: favorite.id.uuidString, commentCount: commentCount)
                            }
                            // Force refresh from server to ensure consistency
                            Task {
                                await forceRefreshComments()
                            }
                        },
                        isHighlighted: targetCommentId == comment.id,
                        mentionedUsers: comment.mentionedUsers ?? []
                    )
                    .id(comment.id)
                    .padding(.vertical, 8)
                    Divider()
                }
            }
        }
    }

    // MARK: - Reply Composer
    var replyComposerView: some View {
        VStack(spacing: 0) {
            Divider()

            // Reply target indicator
            if let replyTarget = replyTarget {
                HStack {
                    Text("Replying to @\(replyTarget.author?.username ?? replyTarget.author?.displayName ?? "user")")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("Cancel") {
                        self.replyTarget = nil
                        self.newComment = ""
                    }
                    .font(.caption)
                    .foregroundColor(.blue)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 12)
            }

            HStack(spacing: 12) {


                ProfileAvatar.smallTappable(
                    avatarUrl: authViewModel.profile?.avatar_url ?? authViewModel.user?.avatar_url,
                    authorId: AuthService.shared.session?.user.id
                )
                .onAppear {
                    let avatar = authViewModel.profile?.avatar_url ?? authViewModel.user?.avatar_url
                    // ReviewDetailView: composer avatarUrl
                }

                MentionTextField(
                    text: $newComment,
                    placeholder: replyTarget == nil ? "Add a comment..." : "Post your reply...",
                    axis: .vertical,
                    externalFocus: $isInputFocused
                )
                .focused($isInputFocused)

                if !newComment.isEmpty {
                    Button(action: {
                        Task { await postComment() }
                    }) {
                        Text("Post")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Color.blue)
                            .clipShape(Capsule())
                    }
                    .transition(.snareBadge)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(.systemBackground))
        }
    }

    func loadComments() async {
        do {
            if isDiscovery {
                // Use cache first for discovery comments too
                let discoveryId = favorite.id.uuidString
                let rawComments: [DiscoveryComment]
                if let cached = discoveryCommentService.cachedComments(for: discoveryId) {
                    rawComments = cached
                } else {
                    rawComments = try await discoveryCommentService.fetchComments(for: discoveryId)
                }
                let roots = rawComments.filter { $0.parentId == nil }
                await MainActor.run { discoveryComments = roots }
            } else {
                // Tip #1 - use cache first
                let reviewId = favorite.id.uuidString
                let rawComments: [ReviewComment]
                if let cached = reviewCommentService.cachedComments(for: reviewId) {
                    rawComments = cached
                } else {
                    rawComments = try await reviewCommentService.fetchComments(for: reviewId)
                }
                let roots = rawComments.filter { $0.parentId == nil }
                await MainActor.run { comments = roots }
            }
        } catch {
        }
    }

    /// Force refresh comments by clearing cache and fetching fresh data
    func forceRefreshComments() async {
        // ReviewDetailView: forceRefreshComments
        do {
            if isDiscovery {
                let discoveryId = favorite.id.uuidString
                discoveryCommentService.clearCache(for: discoveryId)
                let rawComments = try await discoveryCommentService.fetchComments(for: discoveryId)
                let roots = rawComments.filter { $0.parentId == nil }
                await MainActor.run { discoveryComments = roots }
                // ReviewDetailView: fetched discovery comments
            } else {
                let reviewId = favorite.id.uuidString
                reviewCommentService.clearCache(for: reviewId)
                let rawComments = try await reviewCommentService.fetchComments(for: reviewId)
                let roots = rawComments.filter { $0.parentId == nil }
                await MainActor.run { comments = roots }
                // ReviewDetailView: fetched review comments
            }
        } catch {
            // ReviewDetailView: forceRefreshComments failed
        }
    }

    // MARK: - Composer
    func postComment() async {
        let content = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        let parentId = replyTarget?.id
        // ReviewDetailView: postComment

        // Build optimistic placeholder comment
        let tempId = UUID()
        let currentUserId = AuthService.shared.session?.user.id ?? UUID()
        if isDiscovery {
            let placeholder = DiscoveryComment(
                id: tempId,
                discoveryId: favorite.id.uuidString,
                authorId: currentUserId,
                content: content,
                createdAt: Date(),
                parentId: parentId,
                author: authViewModel.profile ?? authViewModel.user,
                mentionedUsers: nil
            )
            await MainActor.run {
                withAnimation(.easeOut) {
                    discoveryComments.append(placeholder)
                }
                if parentId == nil { commentCount += 1 }
            }
        } else {
            let placeholder = ReviewComment(
                id: tempId,
                reviewId: favorite.id.uuidString,
                authorId: currentUserId,
                content: content,
                createdAt: Date(),
                parentId: parentId,
                author: authViewModel.profile ?? authViewModel.user,
                mentionedUsers: nil
            )
            await MainActor.run {
                withAnimation(.easeOut) {
                    comments.append(placeholder)
                }
                if parentId == nil { commentCount += 1 }
            }
        }
        // Scroll to the new optimistic comment
        NotificationCenter.default.post(name: NSNotification.Name("ScrollToComment"), object: tempId)

        // Clear input and dismiss keyboard
        await MainActor.run {
            newComment = ""
            isInputFocused = false
            replyTarget = nil
        }
        Task {
            do {
                if isDiscovery {
                    // ReviewDetailView: posting discovery comment
                    let newCommentObj = try await discoveryCommentService.addComment(discoveryId: favorite.id.uuidString, content: content, parentId: parentId)
                    // ReviewDetailView: discovery comment posted successfully
                    await MainActor.run {
                        if let idx = discoveryComments.firstIndex(where: { $0.id == tempId }) {
                            discoveryComments[idx] = newCommentObj
                        }
                    }
                } else {
                    // ReviewDetailView: posting review comment
                    let newCommentObj = try await reviewCommentService.addComment(reviewId: favorite.id.uuidString, content: content, parentId: parentId)
                    // ReviewDetailView: review comment posted successfully
                    await MainActor.run {
                        if let idx = comments.firstIndex(where: { $0.id == tempId }) {
                            comments[idx] = newCommentObj
                        }
                    }
                }

                // Add a small delay to ensure mentions are processed in the database
                try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds

                // ReviewDetailView: refreshing comments after post
                // Force refresh to get the complete data including mentions
                await forceRefreshComments()
                await loadCommentCount()
                // ReviewDetailView: refresh complete

            } catch {
                // ReviewDetailView: failed to post comment
                await MainActor.run {
                    if isDiscovery {
                        if let idx = discoveryComments.firstIndex(where: { $0.id == tempId }) {
                            discoveryComments.remove(at: idx)
                        }
                    } else {
                        if let idx = comments.firstIndex(where: { $0.id == tempId }) {
                            comments.remove(at: idx)
                        }
                    }
                    if parentId == nil {
                        commentCount = max(0, commentCount - 1)
                    }
                }
            }
        }
    }
}
