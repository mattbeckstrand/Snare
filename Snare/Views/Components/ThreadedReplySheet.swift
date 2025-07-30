import SwiftUI

struct ThreadedReplySheet: View {
    let review: UserFavorite
    let parentComment: ReviewComment
    let currentUserProfile: Profile?
    var onPost: (ReviewComment) -> Void
    
    @Environment(\.dismiss) private var dismiss
    @StateObject private var reviewCommentService = ReviewCommentService.shared
    
    @State private var replyContent: String = ""
    @State private var isPosting = false
    @FocusState private var isComposerFocused: Bool
    
    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 0) {
                parentCommentView
                replyingToView
                composerView
                Spacer()
            }
            .padding(.horizontal, 16)
            .navigationBarTitle("", displayMode: .inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Post") {
                        Task { await postReply() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(replyContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isPosting)
                    .clipShape(Capsule())
                    .overlay(isPosting ? ProgressView() : nil)
                }
            }
            .onAppear {
                isComposerFocused = true
            }
            .swipeToGoBack()
        }
    }
    
    private var parentCommentView: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack {
                if let author = parentComment.author {
                    NavigationLink(destination: ProfileNavigationHelper.profileView(for: parentComment.authorId)) {
                        ProfileAvatar(avatarUrl: author.avatar_url, size: 40)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    ProfileAvatar(avatarUrl: parentComment.author?.avatar_url, size: 40)
                }
                Rectangle()
                    .fill(Color(.systemGray4))
                    .frame(width: 2, height: 30) // Line connecting to the reply
            }
            
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    if let author = parentComment.author {
                        NavigationLink(destination: ProfileNavigationHelper.profileView(for: parentComment.authorId)) {
                            HStack {
                                Text(author.displayName ?? "User")
                                    .fontWeight(.semibold)
                                Text("@\(author.username ?? "user")")
                                    .foregroundColor(.secondary)
                            }
                        }
                        .buttonStyle(PlainButtonStyle())
                    } else {
                        HStack {
                            Text(parentComment.author?.displayName ?? "User")
                                .fontWeight(.semibold)
                            Text("@\(parentComment.author?.username ?? "user")")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                Text(parentComment.content)
            }
        }
    }
    
    private var replyingToView: some View {
        HStack {
            Spacer().frame(width: 40 + 12 + 2) // Avatar width + spacing + line width
            Text("Replying to @\(parentComment.author?.username ?? "user")")
                .foregroundColor(.secondary)
                .font(.footnote)
        }
        .padding(.bottom, 8)
    }
    
    private var composerView: some View {
        HStack(alignment: .top, spacing: 12) {
            if let currentUser = currentUserProfile, let currentUserId = UUID(uuidString: currentUser.id) {
                NavigationLink(destination: UserProfileView(userID: currentUserId)) {
                    ProfileAvatar(avatarUrl: currentUser.avatar_url, size: 40)
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                ProfileAvatar(avatarUrl: currentUserProfile?.avatar_url, size: 40)
            }
            
            MentionTextField(
                text: $replyContent,
                placeholder: "Post your reply",
                axis: .vertical
            )
            .focused($isComposerFocused)
            .lineLimit(2...10)
        }
    }
    
    private func postReply() async {
        let content = replyContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        
        isPosting = true
        do {
            let newComment = try await reviewCommentService.addComment(
                reviewId: review.id.uuidString,
                content: content,
                parentId: parentComment.id
            )
            onPost(newComment)
            dismiss()
        } catch {
            print("Error posting reply: \(error)")
            // TODO: Show an error alert to the user
        }
        isPosting = false
    }
} 