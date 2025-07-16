import SwiftUI

// MARK: - Discovery Comment Row View
struct IGDiscoveryCommentRowView: View {
    let comment: DiscoveryComment
    var onReply: (() -> Void)? = nil
    let onDelete: () -> Void
    var isHighlighted: Bool = false
    
    @State private var showActionDialog = false
    @State private var isPressed = false
    @EnvironmentObject private var authViewModel: AuthViewModel
    
    var body: some View {
        IGDiscoveryCommentRowContent(
            comment: comment,
            isCurrentUserComment: isCurrentUserComment,
            isHighlighted: isHighlighted,
            onReply: onReply,
            onDelete: { showActionDialog = true }
        )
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
                    // reporting not implemented yet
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
    }
    
    private var isCurrentUserComment: Bool {
        guard let currentUserId = authViewModel.user?.id else { return false }
        if let currentUserUUID = UUID(uuidString: currentUserId) {
            return comment.authorId == currentUserUUID
        }
        return false
    }
    
    private func deleteComment() {
        Task {
            do {
                try await DiscoveryCommentService.shared.deleteComment(commentId: comment.id)
                await MainActor.run {
                    onDelete()
                }
            } catch {
                print("Error deleting comment: \(error)")
            }
        }
    }
}

private struct IGDiscoveryCommentRowContent: View {
    let comment: DiscoveryComment
    let isCurrentUserComment: Bool
    let isHighlighted: Bool
    var onReply: (() -> Void)?
    var onDelete: () -> Void
    
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ProfileAvatar.small(avatarUrl: comment.author?.avatar_url)
                .frame(width: 40, height: 40)
                .clipShape(Circle())
                .overlay(Circle().stroke(Color(.systemGray4), lineWidth: 1.5))
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(comment.author?.display_name ?? comment.author?.username ?? "Unknown")
                        .font(.system(size: 16, weight: .semibold))
                    Text(timeAgoString(from: comment.createdAt))
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                Text(comment.content)
                    .font(.system(size: 15))
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: { onReply?() }) {
                    Text("Reply")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.blue)
                }
                .buttonStyle(PlainButtonStyle())
            }
            Spacer()
            if isCurrentUserComment {
                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .foregroundColor(.red)
                }
            }
        }
        .padding(.vertical, 4)
    }
    
    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
} 