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
                // Parent comment context
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .center, spacing: 0) {
                        ProfileAvatar(avatarUrl: parentComment.author?.avatar_url, size: 40)
                        
                        Rectangle()
                            .fill(Color.gray.opacity(0.4))
                            .frame(width: 2)
                            .padding(.vertical, 4)
                            .frame(maxHeight: .infinity)
                    }
                    .frame(maxHeight: 60) // Limit height of parent display
                    
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Text(parentComment.author?.displayName ?? "User")
                                .fontWeight(.bold)
                            Text("@\(parentComment.author?.username ?? "user")")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        Text(parentComment.content)
                            .fixedSize(horizontal: false, vertical: true)
                        
                        Text("Replying to @\(parentComment.author?.username ?? "user")")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.top, 2)
                    }
                }
                .padding([.top, .horizontal])
                
                // Composer
                HStack(alignment: .top, spacing: 12) {
                    ProfileAvatar(avatarUrl: currentUserProfile?.avatar_url, size: 40)
                    
                    TextField("Post your reply", text: $replyContent, axis: .vertical)
                        .focused($isComposerFocused)
                        .lineLimit(1...5)
                }
                .padding()

                Spacer()
            }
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
        }
    }
    
    private func postReply() async {
        let content = replyContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        
        isPosting = true
        do {
            let newComment = try await reviewCommentService.addComment(
                reviewId: review.id,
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