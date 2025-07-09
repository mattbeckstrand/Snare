import SwiftUI

// MARK: - Instagram-style Comment Row View
struct IGCommentRowView: View {
    let comment: ReviewComment
    var onReply: (() -> Void)? = nil
    let onDelete: () -> Void
    
    @State private var showDeleteAlert = false
    @EnvironmentObject private var authViewModel: AuthViewModel
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Profile avatar
            ProfileAvatar.small(avatarUrl: comment.author?.avatar_url)
            
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(comment.author?.display_name ?? comment.author?.username ?? "Unknown")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                    Text(timeAgoString(from: comment.createdAt))
                        .font(.system(size: 12))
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
                        .padding(.top, 2)
                }
            }
            Spacer()
            // Like button (stub, not functional yet)
            VStack(spacing: 2) {
                Button(action: {}) {
                    Image(systemName: "heart")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.secondary)
                }
                // Like count (stub)
                // Text("0")
                //     .font(.system(size: 12))
                //     .foregroundColor(.secondary)
            }
            // More (delete) for own comment
            if isCurrentUserComment {
                Button(action: { showDeleteAlert = true }) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
            }
        }
        .alert("Delete Comment", isPresented: $showDeleteAlert) {
            Button("Delete", role: .destructive) {
                deleteComment()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Are you sure you want to delete this comment?")
        }
        .onLongPressGesture {
            if isCurrentUserComment {
                showDeleteAlert = true
            }
        }
    }
    
    private var isCurrentUserComment: Bool {
        guard let currentUserId = authViewModel.user?.id else { return false }
        return comment.authorId.uuidString == currentUserId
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
    
    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
} 