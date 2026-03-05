import SwiftUI

// NOTE: Former UserRepliesView helpers removed; using shared RepliesView now.

// MARK: - Improved Comment Row
struct ImprovedCommentRow: View {
    enum ParentType {
        case review(id: String)
        case discovery(id: String)
    }
    
    let parent: ParentType
    let comment: Codable
    let onReply: () -> Void
    let onDelete: () -> Void
    
    @State private var showActionSheet = false
    @State private var showReportSheet = false
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var isLoadingLike = false
    @State private var navigateToParentContent = false
    @State private var commentCount = 0
    
    @EnvironmentObject private var authViewModel: AuthViewModel
    private var reviewCommentService = ReviewCommentService.shared
    private var discoveryCommentService = DiscoveryCommentService.shared
    private let commentLikeService = CommentLikeService.shared
    
    // Computed properties
    private var commentId: UUID? {
        if let reviewComment = comment as? ReviewComment { return reviewComment.id }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.id }
        return nil
    }
    
    private var author: Profile? {
        if let reviewComment = comment as? ReviewComment { return reviewComment.author }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.author }
        return nil
    }
    
    private var content: String {
        if let reviewComment = comment as? ReviewComment { return reviewComment.content }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.content }
        return ""
    }
    
    private var createdAt: Date {
        if let reviewComment = comment as? ReviewComment { return reviewComment.createdAt }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.createdAt }
        return Date()
    }
    
    private var authorId: UUID? {
        if let reviewComment = comment as? ReviewComment { return reviewComment.authorId }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.authorId }
        return nil
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                // Profile Avatar - using smallTappable for consistency with TwitterCommentRow
                ProfileAvatar.smallTappable(
                    avatarUrl: author?.avatar_url,
                    authorId: authorId
                )
                
                // Main content - structured like TwitterCommentRow
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            // Header with name and timestamp - consistent with TwitterCommentRow
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                if let author = author, let authorId = authorId {
                                    NavigationLink(destination: ProfileNavigationHelper.profileView(for: authorId, showCustomNavBar: true)) {
                                        Text(author.displayName ?? author.username ?? "Unknown")
                                            .appTextStyle(.secondary)
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                } else {
                                    Text(author?.displayName ?? author?.username ?? "Unknown")
                                        .appTextStyle(.secondary)
                                }
                                Text(timeAgoString(from: createdAt))
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.secondary)
                            }
                            
                            // Comment text - using default text styling for consistency
                            Text(content)
                                .foregroundColor(.primary)
                                .lineLimit(nil)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        
                        // Three-dot menu button - consistent with TwitterCommentRow
                        Button(action: { showActionSheet = true }) {
                            Image(systemName: "ellipsis")
                                .appTextStyle(.secondary)
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 4)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    
                    // Action buttons - styled like TwitterCommentRow
                    HStack(spacing: 0) {
                        // Reply button
                        Button(action: onReply) {
                            HStack(spacing: 6) {
                                Image(systemName: "message")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.secondary)
                                if commentCount > 0 {
                                    Text("\(commentCount)")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(.trailing, 14)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        // Like button
                        Button(action: toggleLike) {
                            HStack(spacing: 6) {
                                Image(systemName: isLiked ? "heart.fill" : "heart")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(isLiked ? .red : .secondary)
                                if likeCount > 0 {
                                    Text("\(likeCount)")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(isLiked ? .red : .secondary)
                                }
                            }
                            .padding(.leading, 14)
                            .padding(.trailing, 14)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .disabled(isLoadingLike)
                        
                        Spacer()
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                navigateToParentContent = true
            }
            .padding(.vertical, 2)
        }
        .onAppear(perform: loadSocialCounts)
        .confirmationDialog("Options", isPresented: $showActionSheet, titleVisibility: .hidden) {
            if isCurrentUserComment {
                Button("Delete", role: .destructive, action: deleteComment)
            } else {
                Button("Report", action: { showReportSheet = true })
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showReportSheet) {
            ReportSheet(
                contentType: .comment(id: (comment as? ReviewComment)?.id ?? (comment as? DiscoveryComment)?.id ?? UUID()),
                onDismiss: {
                    showReportSheet = false
                }
            )
        }
    }
    
    private var isCurrentUserComment: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id.uuidString, let authorId = authorId else {
            return false
        }
        // Convert both to lowercase strings for case-insensitive comparison
        let currentUserIdLower = currentUserId.lowercased()
        let authorIdLower = authorId.uuidString.lowercased()
        return currentUserIdLower == authorIdLower
    }
    
    // Use a static set to track comments being deleted to prevent duplicates
    private static var deletingComments = Set<UUID>()
    
    private func deleteComment() {
        guard let commentId = commentId else { return }
        
        guard !Self.deletingComments.contains(commentId) else {
            return
        }
        
        Self.deletingComments.insert(commentId)
        
        Task {
            do {
                switch parent {
                case .review:
                    try await reviewCommentService.deleteComment(commentId: commentId)
                case .discovery:
                    try await discoveryCommentService.deleteComment(commentId: commentId)
                }
                await MainActor.run {
                    onDelete()
                    // Remove from deleting set after successful deletion
                    Self.deletingComments.remove(commentId)
                }
            } catch {
                await MainActor.run {
                    // Remove from deleting set on error
                    Self.deletingComments.remove(commentId)
                }
            }
        }
    }
    
    private func toggleLike() {
        guard let commentId = commentId, !isLoadingLike else { return }
        isLoadingLike = true

        Task {
            do {
                if isLiked {
                    try await commentLikeService.unlikeComment(commentId)
                } else {
                    try await commentLikeService.likeComment(commentId)
                }
                let liked = try await commentLikeService.hasLikedComment(commentId)
                let count = try await commentLikeService.getLikeCount(for: commentId)

                await MainActor.run {
                    self.isLiked = liked
                    self.likeCount = count
                    self.isLoadingLike = false
                }
            } catch {
                await MainActor.run { isLoadingLike = false }
            }
        }
    }
    
    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    private func loadSocialCounts() {
        Task {
            await loadLikeState()
            await loadCommentCount()
        }
    }
    
    private func loadLikeState() {
        Task {
            do {
                guard let id = commentId else { return }
                async let likedResult = commentLikeService.hasLikedComment(id)
                async let countResult = commentLikeService.getLikeCount(for: id)
                let liked = try await likedResult
                let count = try await countResult

                await MainActor.run {
                    self.isLiked = liked
                    self.likeCount = count
                }
            } catch {
                // Error loading like state
            }
        }
    }
    
    private func loadCommentCount() {
        Task {
            guard let id = commentId else { return }
            do {
                let count: Int
                switch parent {
                case .review:
                    count = try await reviewCommentService.getReplyCount(for: id)
                case .discovery:
                    count = try await discoveryCommentService.getReplyCount(for: id)
                }
                await MainActor.run { self.commentCount = count }
            } catch {
                await MainActor.run { self.commentCount = 0 }
            }
        }
    }
}
