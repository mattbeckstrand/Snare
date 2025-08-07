import SwiftUI

struct ThreadedReplySheet: View {
    let review: UserFavorite
    let parentComment: Codable // Changed from ReviewComment to Codable to support both types
    let currentUserProfile: Profile?
    var onPost: (Codable) -> Void // Changed to accept Codable
    
    @Environment(\.dismiss) private var dismiss
    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @StateObject private var discoveryCommentService = DiscoveryCommentService.shared
    @EnvironmentObject private var authViewModel: AuthViewModel
    
    @State private var replyContent: String = ""
    @State private var isPosting = false
    @FocusState private var isComposerFocused: Bool
    
    // Helper computed properties to work with both comment types
    private var parentCommentId: UUID? {
        if let reviewComment = parentComment as? ReviewComment { return reviewComment.id }
        if let discoveryComment = parentComment as? DiscoveryComment { return discoveryComment.id }
        return nil
    }
    
    private var parentCommentAuthor: Profile? {
        if let reviewComment = parentComment as? ReviewComment { return reviewComment.author }
        if let discoveryComment = parentComment as? DiscoveryComment { return discoveryComment.author }
        return nil
    }
    
    private var parentCommentContent: String {
        if let reviewComment = parentComment as? ReviewComment { return reviewComment.content }
        if let discoveryComment = parentComment as? DiscoveryComment { return discoveryComment.content }
        return ""
    }
    
    private var parentCommentAuthorId: UUID? {
        if let reviewComment = parentComment as? ReviewComment { return reviewComment.authorId }
        if let discoveryComment = parentComment as? DiscoveryComment { return discoveryComment.authorId }
        return nil
    }
    
    private var isReviewComment: Bool {
        return parentComment is ReviewComment
    }
    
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
                ProfileAvatar.tappable(
                    avatarUrl: parentCommentAuthor?.avatar_url,
                    authorId: parentCommentAuthorId,
                    size: 40
                )
                Rectangle()
                    .fill(Color(.systemGray4))
                    .frame(width: 2, height: 30) // Line connecting to the reply
            }
            
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    if let author = parentCommentAuthor {
                        NavigationLink(destination: ProfileNavigationHelper.profileView(for: parentCommentAuthorId ?? UUID())) {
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
                            Text(parentCommentAuthor?.displayName ?? "User")
                                .fontWeight(.semibold)
                            Text("@\(parentCommentAuthor?.username ?? "user")")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                Text(parentCommentContent)
            }
        }
    }
    
    private var replyingToView: some View {
        HStack {
            Spacer().frame(width: 40 + 12 + 2) // Avatar width + spacing + line width
            Text("Replying to @\(parentCommentAuthor?.username ?? "user")")
                .foregroundColor(.secondary)
                .font(.footnote)
        }
        .padding(.bottom, 8)
    }
    
    private var composerView: some View {
        HStack(alignment: .top, spacing: 12) {
            ProfileAvatar.tappable(
                avatarUrl: authViewModel.profile?.avatar_url ?? authViewModel.user?.avatar_url,
                authorId: currentUserProfile.flatMap { UUID(uuidString: $0.id) },
                size: 40
            )
            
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
        guard !content.isEmpty, let parentId = parentCommentId else { return }
        
        isPosting = true
        do {
            let newComment: Codable
            if isReviewComment {
                if let reviewComment = parentComment as? ReviewComment {
                    newComment = try await reviewCommentService.addComment(
                        reviewId: reviewComment.reviewId,
                        content: content,
                        parentId: parentId
                    )
                } else {
                    throw NSError(domain: "ThreadedReplySheet", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid comment type"])
                }
            } else {
                if let discoveryComment = parentComment as? DiscoveryComment {
                    newComment = try await discoveryCommentService.addComment(
                        discoveryId: discoveryComment.discoveryId,
                        content: content,
                        parentId: parentId
                    )
                } else {
                    throw NSError(domain: "ThreadedReplySheet", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid comment type"])
                }
            }
            onPost(newComment)
            dismiss()
        } catch {
                            // Show an error alert to the user
        }
        isPosting = false
    }
} 