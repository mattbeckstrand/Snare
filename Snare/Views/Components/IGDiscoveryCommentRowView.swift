import SwiftUI

// MARK: - Discovery Comment Row View
struct IGDiscoveryCommentRowView: View {
    let comment: DiscoveryComment
    var onReply: (() -> Void)? = nil
    let onDelete: () -> Void
    var isHighlighted: Bool = false
    
    @State private var showActionDialog = false
    @EnvironmentObject private var authViewModel: AuthViewModel
    
    var body: some View {
        IGDiscoveryCommentRowContent(
            comment: comment,
            isCurrentUserComment: isCurrentUserComment,
            isHighlighted: isHighlighted,
            onReply: onReply,
            onMoreOptions: { showActionDialog = true }
        )
        .contentShape(Rectangle())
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
    var onMoreOptions: () -> Void
    
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            if let author = comment.author {
                NavigationLink(destination: ProfileNavigationHelper.profileView(for: comment.authorId)) {
                    ProfileAvatar.small(avatarUrl: author.avatar_url)
                        .frame(width: 40, height: 40)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color(.systemGray4), lineWidth: 1.5))
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                ProfileAvatar.small(avatarUrl: comment.author?.avatar_url)
                    .frame(width: 40, height: 40)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color(.systemGray4), lineWidth: 1.5))
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    if let author = comment.author {
                        NavigationLink(destination: ProfileNavigationHelper.profileView(for: comment.authorId)) {
                            Text(author.display_name ?? author.username ?? "Unknown")
                                .appTextStyle(.body)
                        }
                        .buttonStyle(PlainButtonStyle())
                    } else {
                        Text(comment.author?.display_name ?? comment.author?.username ?? "Unknown")
                            .appTextStyle(.body)
                    }
                    Text(timeAgoString(from: comment.createdAt))
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                Text(comment.content)
                    .appTextStyle(.secondary)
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
                Button(action: onMoreOptions) {
                    Image(systemName: "ellipsis")
                        .foregroundColor(.primary)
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