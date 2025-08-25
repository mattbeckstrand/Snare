import SwiftUI
import UIKit

// MARK: - Discovery Comments Sheet
struct DiscoveryCommentsSheet: View {
    let discovery: Discovery
    @Binding var commentCount: Int
    let onDismiss: () -> Void
    var targetCommentId: UUID? = nil // NEW: for deep link/reply focus

    @State private var comments: [DiscoveryComment] = []
    @State private var newComment = ""
    @State private var isLoading = false
    @State private var isPostingComment = false
    @State private var keyboardHeight: CGFloat = 0
    @State private var replyingTo: DiscoveryComment? = nil
    @State private var replyParent: DiscoveryComment? = nil // Track the top-level comment for reply
    @State private var keyboardWillShow: NSObjectProtocol? = nil
    @State private var keyboardWillHide: NSObjectProtocol? = nil
    @State private var expandedComments: Set<UUID> = [] // Track which comments have their replies shown
    @State private var repliesShown: [UUID: Int] = [:] // Track how many replies are shown per comment
    @State private var inputBarHeight: CGFloat = 44 // Approximate height of input bar only
    @State private var highlightedCommentId: UUID? = nil // NEW: for highlight
    @FocusState private var isInputFocused: Bool // NEW: for keyboard dismissal

    @StateObject private var discoveryCommentService = DiscoveryCommentService.shared
    @EnvironmentObject private var authViewModel: AuthViewModel

    // NEW: Pre-group comments outside the body to reduce compile complexity
    private var groupedComments: [UUID?: [DiscoveryComment]] {
        Dictionary(grouping: comments, by: { $0.parentId })
    }

    private var replyPrefix: String {
        if let replyingTo = replyingTo, let replyParent = replyParent, replyingTo.id != replyParent.id {
            let username = replyingTo.author?.username ?? replyingTo.author?.display_name ?? "user"
            return "@\(username) "
        }
        return ""
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Comments")
                    .font(.headline)
                Spacer()
                Button("Done") {
                    onDismiss()
                }
            }
            .padding()
            
            // Comments list
            if isLoading {
                Spacer()
                ProgressView()
                Spacer()
            } else {
                ScrollViewReader { scrollProxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            let topLevel = groupedComments[nil] ?? []
                            if topLevel.isEmpty {
                                VStack(spacing: 12) {
                                    Image(systemName: "message")
                                        .font(.system(size: 32))
                                        .foregroundColor(.secondary)
                                    Text("No comments yet")
                                        .font(.headline)
                                        .foregroundColor(.secondary)
                                    Text("Be the first to share your thoughts!")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .padding(.top, 60)
                            } else {
                                LazyVStack(spacing: 0) {
                                    ForEach(topLevel) { comment in
                                        TwitterCommentRow(
                                            parent: .discovery(id: discovery.id.uuidString),
                                            comment: comment,
                                            onReply: {
                                                replyingTo = comment
                                                replyParent = comment
                                                if newComment.isEmpty {
                                                    newComment = ""
                                                }
                                                DispatchQueue.main.async {
                                                    scrollProxy.scrollTo(comment.id, anchor: .center)
                                                }
                                            },
                                            onDelete: {
                                                // Immediately remove from UI for instant feedback
                                                if let index = comments.firstIndex(where: { $0.id == comment.id }) {
                                                    comments.remove(at: index)
                                                    commentCount = max(0, commentCount - 1)
                                                }
                                                // Actually delete from database
                                                Task {
                                                    do {
                                                        try await discoveryCommentService.deleteComment(commentId: comment.id)
                                                        // Force refresh to ensure consistency
                                                        await loadComments()
                                                    } catch {
                                                        // Revert UI change on error
                                                        await loadComments()
                                                    }
                                                }
                                            },
                                            isHighlighted: highlightedCommentId == comment.id
                                        )
                                        .id(comment.id)
                                        .padding(.vertical, 8)
                                        
                                        Divider()

                                        // Show replies if expanded
                                        if expandedComments.contains(comment.id) {
                                            let replies = groupedComments[comment.id] ?? []
                                            let shownReplies = Array(replies.prefix(repliesShown[comment.id] ?? 9))
                                            
                                            ForEach(shownReplies) { reply in
                                                TwitterCommentRow(
                                                    parent: .discovery(id: discovery.id.uuidString),
                                                    comment: reply,
                                                    onReply: {
                                                        replyingTo = reply
                                                        replyParent = comment
                                                        if newComment.isEmpty {
                                                            newComment = ""
                                                        }
                                                        DispatchQueue.main.async {
                                                            scrollProxy.scrollTo(reply.id, anchor: .center)
                                                        }
                                                    },
                                                    onDelete: {
                                                        // Immediately remove from UI for instant feedback
                                                        if let index = comments.firstIndex(where: { $0.id == reply.id }) {
                                                            comments.remove(at: index)
                                                            commentCount = max(0, commentCount - 1)
                                                        }
                                                        // Actually delete from database
                                                        Task {
                                                            do {
                                                                try await discoveryCommentService.deleteComment(commentId: reply.id)
                                                                // Force refresh to ensure consistency
                                                                await loadComments()
                                                            } catch {
                                                                // Revert UI change on error
                                                                await loadComments()
                                                            }
                                                        }
                                                    },
                                                    isHighlighted: highlightedCommentId == reply.id
                                                )
                                                .id(reply.id)
                                                .padding(.leading, 32)
                                                .padding(.vertical, 8)
                                                
                                                Divider()
                                            }
                                            
                                            // Show more replies button if there are more
                                            if replies.count > shownReplies.count {
                                                Button(action: {
                                                    repliesShown[comment.id] = min(replies.count, (repliesShown[comment.id] ?? 9) + 9)
                                                }) {
                                                    Text("Show \(min(9, replies.count - shownReplies.count)) more replies")
                                                        .font(.footnote)
                                                        .foregroundColor(.blue)
                                                }
                                                .padding(.leading, 32)
                                                .padding(.vertical, 8)
                                            }
                                        } else if let replies = groupedComments[comment.id], !replies.isEmpty {
                                            // Show "Show replies" button
                                            Button(action: {
                                                expandedComments.insert(comment.id)
                                                repliesShown[comment.id] = min(9, replies.count)
                                            }) {
                                                Text("Show \(replies.count) \(replies.count == 1 ? "reply" : "replies")")
                                                    .font(.footnote)
                                                    .foregroundColor(.blue)
                                            }
                                            .padding(.leading, 32)
                                            .padding(.vertical, 8)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                    .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ScrollToComment"))) { notification in
                        if let commentId = notification.object as? UUID {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                scrollProxy.scrollTo(commentId, anchor: .center)
                            }
                        }
                    }
                }
            }
            
            // Input bar
            VStack(spacing: 0) {
                Divider()
                HStack(spacing: 12) {
                    ProfileAvatar.smallTappable(
                        avatarUrl: authViewModel.user?.avatar_url,
                        authorId: AuthService.shared.session?.user.id
                    )
                    
                    VStack(alignment: .leading, spacing: 4) {
                        if let currentReply = replyingTo {
                            HStack {
                                Text("Replying to \(currentReply.author?.username ?? currentReply.author?.display_name ?? "user")")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Button("Cancel") {
                                    replyingTo = nil
                                    replyParent = nil
                                    newComment = ""
                                }
                                .font(.caption)
                                .foregroundColor(.blue)
                            }
                        }
                        
                        MentionTextField(
                            text: $newComment,
                            placeholder: replyPrefix + "Post your reply...",
                            axis: .vertical
                        )
                        .focused($isInputFocused)
                        .lineLimit(1...4)
                    }
                    
                    Button("Post") {
                        Task { await postComment() }
                    }
                    .disabled(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isPostingComment)
                    .foregroundColor(.blue)
                    .appTextStyle(.body)
                }
                .contentShape(Rectangle())
                .onTapGesture { isInputFocused = true }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color(.systemBackground))
            }
        }
        .background(Color(.systemBackground))
        .onTapGesture {
            // Dismiss keyboard when tapping outside the text field
            isInputFocused = false
        }
        .onAppear {
            loadComments()
            let grouped = groupedComments
            let topLevel = grouped[nil] ?? []
            for comment in topLevel {
                repliesShown[comment.id] = (grouped[comment.id]?.count ?? 0)
            }
            // If targetCommentId is set, expand and scroll to it
            if let targetId = targetCommentId {
                // Wait for comments to load
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    if let targetComment = comments.first(where: { $0.id == targetId }) {
                        // If it's a reply, expand the parent comment
                        if let parentId = targetComment.parentId {
                            expandedComments.insert(parentId)
                            let replies = comments.filter { $0.parentId == parentId }
                            if let idx = replies.firstIndex(where: { $0.id == targetId }) {
                                // Show enough replies to include the target
                                repliesShown[parentId] = min(((idx / 9) + 1) * 9, replies.count)
                            }
                        }
                        // Highlight and scroll
                        highlightedCommentId = targetId
                        NotificationCenter.default.post(name: NSNotification.Name("ScrollToComment"), object: targetId)
                        // Remove highlight after 2 seconds
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            highlightedCommentId = nil
                        }
                    }
                }
            }
        }
    }
    
    private func loadComments() {
        isLoading = true
        Task {
            do {
                let loaded = try await discoveryCommentService.fetchComments(for: discovery.id.uuidString)
                await MainActor.run {
                    comments = loaded
                    commentCount = loaded.count
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                }
            }
        }
    }
    
    private func postComment() async {
        let content = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        // DiscoveryCommentsSheet: postComment tapped

        // Build optimistic placeholder
        let tempId = UUID()
        let currentUserId = AuthService.shared.session?.user.id ?? UUID()
        let placeholder = DiscoveryComment(
            id: tempId,
            discoveryId: discovery.id.uuidString,
            authorId: currentUserId,
            content: content,
            createdAt: Date(),
            parentId: replyingTo?.id,
            author: authViewModel.profile ?? authViewModel.user,
            mentionedUsers: nil
        )
        await MainActor.run {
            withAnimation(.easeOut) {
                comments.append(placeholder)
            }
            commentCount += 1
            newComment = ""
            replyingTo = nil
            replyParent = nil
            isInputFocused = false
        }
        // Scroll to the optimistic comment
        NotificationCenter.default.post(name: NSNotification.Name("ScrollToComment"), object: tempId)

        // Fire the real request
        do {
            // DiscoveryCommentsSheet: sending comment to server
            let newCommentObj = try await discoveryCommentService.addComment(
                discoveryId: discovery.id.uuidString,
                content: content,
                parentId: placeholder.parentId
            )
            // DiscoveryCommentsSheet: server returned comment
            await MainActor.run {
                if let idx = comments.firstIndex(where: { $0.id == tempId }) {
                    comments[idx] = newCommentObj
                }
            }
        } catch {
            // DiscoveryCommentsSheet: failed to post comment
            await MainActor.run {
                if let idx = comments.firstIndex(where: { $0.id == tempId }) {
                    comments.remove(at: idx)
                    commentCount = max(0, commentCount - 1)
                }
            }
        }
    }
} 