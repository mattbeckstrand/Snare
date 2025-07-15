import SwiftUI

// MARK: - Instagram-style Comment Row View
struct IGCommentRowView: View {
    let comment: ReviewComment
    var onReply: (() -> Void)? = nil
    let onDelete: () -> Void
    var isHighlighted: Bool = false // NEW: for highlighting liked comments
    
    @State private var showActionDialog = false
    @State private var isPressed = false
    @State private var showReportSheet = false
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var isLoadingLike = false
    @EnvironmentObject private var authViewModel: AuthViewModel
    
    var body: some View {
        IGCommentRowContent(
            comment: comment,
            isLiked: isLiked,
            likeCount: likeCount,
            isCurrentUserComment: isCurrentUserComment,
            isLoadingLike: isLoadingLike,
            isHighlighted: isHighlighted,
            onReply: onReply,
            onDelete: { showActionDialog = true },
            onLike: toggleLike
        )
        .onAppear {
            loadLikeState()
        }
        .contentShape(Rectangle())
        .scaleEffect(isPressed ? 0.97 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isPressed)
        .gesture(
            LongPressGesture(minimumDuration: 0.5)
                .onChanged { _ in
                    if !isPressed {
                        isPressed = true
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                }
                .onEnded { _ in
                    isPressed = false
                    showActionDialog = true
                }
        )
        .transition(.scale.combined(with: .opacity))
        .confirmationDialog(
            isCurrentUserComment ? "Comment Options" : "Report Comment",
            isPresented: $showActionDialog,
            titleVisibility: .visible
        ) {
            if isCurrentUserComment {
                Button {
                    deleteComment()
                } label: {
                    Label("Delete Comment", systemImage: "trash")
                }
            } else {
                Button {
                    reportComment()
                } label: {
                    Label("Report Comment", systemImage: "exclamationmark.bubble")
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            if isCurrentUserComment {
                Text("Are you sure you want to delete this comment? This action cannot be undone.")
            } else {
                Text("Do you want to report this comment as inappropriate or abusive?")
            }
        }
        .sheet(isPresented: $showReportSheet) {
            ReportCommentSheet(comment: comment, onDismiss: { showReportSheet = false })
        }
    }
    
    private var isCurrentUserComment: Bool {
        guard let currentUserId = authViewModel.user?.id else { return false }
        // comment.authorId is UUID, currentUserId is String
        if let currentUserUUID = UUID(uuidString: currentUserId) {
            return comment.authorId == currentUserUUID
        }
        return false
    }
    
    private func deleteComment() {
        Task {
            do {
                try await ReviewCommentService.shared.deleteComment(commentId: comment.id)
                await MainActor.run {
                    onDelete()
                }
            } catch {
                print("Error deleting comment: \(error)")
            }
        }
    }
    
    private func reportComment() {
        print("[DEBUG] Report button tapped for comment: \(comment.id)")
        showReportSheet = true
    }
    
    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    private func loadLikeState() {
        Task {
            do {
                async let liked = ReviewCommentService.shared.hasLikedComment(comment.id)
                async let count = ReviewCommentService.shared.getLikeCount(for: comment.id)
                let (isLikedResult, likeCountResult) = await (try liked, try count)
                await MainActor.run {
                    self.isLiked = isLikedResult ?? false
                    self.likeCount = likeCountResult ?? 0
                }
            } catch {
                print("Error loading like state: \(error)")
            }
        }
    }
    
    private func toggleLike() {
        guard !isCurrentUserComment, !isLoadingLike else { return }
        isLoadingLike = true
        
        Task {
            do {
                if isLiked {
                    try await ReviewCommentService.shared.unlikeComment(comment.id)
                } else {
                    try await ReviewCommentService.shared.likeComment(comment.id)
                }
                
                await MainActor.run {
                    isLiked.toggle()
                    likeCount += isLiked ? 1 : -1
                    isLoadingLike = false
                }
            } catch {
                await MainActor.run {
                    isLoadingLike = false
                }
                print("Error toggling like: \(error)")
            }
        }
    }
}

private struct IGCommentRowContent: View {
    let comment: ReviewComment
    let isLiked: Bool
    let likeCount: Int
    let isCurrentUserComment: Bool
    let isLoadingLike: Bool
    let isHighlighted: Bool
    var onReply: (() -> Void)?
    var onDelete: () -> Void
    var onLike: () -> Void
    @State private var animateLike = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            // Profile avatar with border and shadow
            ProfileAvatar.small(avatarUrl: comment.author?.avatar_url)
                .frame(width: 40, height: 40)
                .clipShape(Circle())
                .overlay(Circle().stroke(Color(.systemGray4), lineWidth: 1.5))
                .shadow(color: Color(.systemGray3).opacity(0.3), radius: 2, x: 0, y: 1)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(comment.author?.display_name ?? comment.author?.username ?? "Unknown")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                    Text(timeAgoString(from: comment.createdAt))
                        .font(.system(size: 13, weight: .regular))
                        .foregroundColor(.secondary)
                }
                Text(comment.content)
                    .font(.system(size: 15))
                    .foregroundColor(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: { onReply?() }) {
                    Text("Reply")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.blue)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                        .background(Color(.systemGray6))
                        .clipShape(Capsule())
                }
                .buttonStyle(PlainButtonStyle())
            }
            Spacer()
            // Like button
            VStack(spacing: 2) {
                Button(action: {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) {
                        animateLike = true
                    }
                    onLike()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        animateLike = false
                    }
                }) {
                    Image(systemName: isLiked ? "heart.fill" : "heart")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(isLiked ? Color.red : Color(.systemGray3))
                        .scaleEffect(animateLike ? 1.3 : 1.0)
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(isCurrentUserComment || isLoadingLike)
                Text("\(likeCount)")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
            // More (delete) for own comment
            if isCurrentUserComment {
                Button(action: { onDelete() }) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isHighlighted ? Color.blue.opacity(0.1) : Color(.systemGray6))
                .shadow(color: Color(.systemGray3).opacity(0.18), radius: 6, x: 0, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isHighlighted ? Color.blue.opacity(0.3) : Color.clear, lineWidth: 2)
        )
        .scaleEffect(isHighlighted ? 1.02 : 1.0)
        .animation(.easeInOut(duration: 0.3), value: isHighlighted)
        .padding(.vertical, 4)
        .contentShape(Rectangle()) // Ensures the long-press covers the whole row
        // Remove any default tap effect by not using Button for the row itself
    }
    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
} 