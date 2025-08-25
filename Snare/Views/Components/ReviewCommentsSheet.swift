import SwiftUI
import UIKit

// MARK: - Review Comments Sheet
struct ReviewCommentsSheet: View {
    let review: UserFavorite
    @Binding var commentCount: Int
    let onDismiss: () -> Void
    var targetCommentId: UUID? = nil // NEW: for deep link/reply focus

    @State private var comments: [ReviewComment] = []
    @State private var newComment = ""
    @State private var isLoading = false
    @State private var isPostingComment = false
    @State private var keyboardHeight: CGFloat = 0
    @State private var replyingTo: ReviewComment? = nil
    @State private var replyParent: ReviewComment? = nil // Track the top-level comment for reply
    @State private var keyboardWillShow: NSObjectProtocol? = nil
    @State private var keyboardWillHide: NSObjectProtocol? = nil
    @State private var expandedComments: Set<UUID> = [] // Track which comments have their replies shown
    @State private var repliesShown: [UUID: Int] = [:] // Track how many replies are shown per comment
    @State private var inputBarHeight: CGFloat = 44 // Approximate height of input bar only
    @State private var highlightedCommentId: UUID? = nil // NEW: for highlight
    @FocusState private var isInputFocused: Bool // NEW: for keyboard dismissal

    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @EnvironmentObject private var authViewModel: AuthViewModel

    // NEW: Pre-group comments outside the body to reduce compile complexity
    private var groupedComments: [UUID?: [ReviewComment]] {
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
            // Drag indicator & header
            VStack(spacing: 0) {
                Capsule()
                    .fill(Color.gray.opacity(0.25))
                    .frame(width: 40, height: 5)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
                HStack {
                    Spacer()
                    Text("Comments")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
            .background(Color(.systemBackground).opacity(0.98))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Color.black.opacity(0.04), radius: 2, x: 0, y: 1)
            Divider()
            // Comments list
            ScrollViewReader { scrollProxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        let grouped = groupedComments
                        let topLevel = grouped[nil] ?? []
                        Group {
                            if isLoading {
                                VStack {
                                    Spacer()
                                    ProgressView()
                                    Text("Loading comments...")
                                        .appTextStyle(.secondary)
                                        .foregroundColor(.secondary)
                                        .padding(.top, 8)
                                    Spacer()
                                }
                            } else if comments.isEmpty {
                                VStack {
                                    Spacer()
                                    Image(systemName: "message")
                                        .appTextStyle(.display)
                                        .foregroundColor(.gray.opacity(0.5))
                                    Text("No comments yet")
                                        .appTextStyle(.body)
                                        .foregroundColor(.secondary)
                                        .padding(.top, 12)
                                    Text("Be the first to comment!")
                                        .appTextStyle(.secondary)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                }
                            } else {
                                LazyVStack(spacing: 0) {
                                    ForEach(topLevel) { comment in
                                        TwitterCommentRow(
                                            parent: .review(id: review.id.uuidString),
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
                                                                try await reviewCommentService.deleteComment(commentId: comment.id)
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

                                        if let replies = grouped[comment.id], !replies.isEmpty {
                                            let totalReplies = replies.count
                                            let shown = repliesShown[comment.id] ?? 0
                                            let isExpanded = expandedComments.contains(comment.id)
                                            let toShow = isExpanded ? min(shown, totalReplies) : 0
                                            let visibleReplies = Array(replies.prefix(toShow))
                                            
                                            ForEach(visibleReplies) { reply in
                                                TwitterCommentRow(
                                                    parent: .review(id: review.id.uuidString),
                                                    comment: reply,
                                                    onReply: {
                                                        replyingTo = reply
                                                        replyParent = comment
                                                        if newComment.isEmpty || !newComment.hasPrefix("@\(reply.author?.username ?? reply.author?.display_name ?? "user") ") {
                                                            newComment = "@\(reply.author?.username ?? reply.author?.display_name ?? "user") "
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
                                                                try await reviewCommentService.deleteComment(commentId: reply.id)
                                                                // Force refresh to ensure consistency
                                                                await loadComments()
                                                            } catch {
                                                                // Revert UI change on error
                                                                await loadComments()
                                                            }
                                                        }
                                                    },
                                                    isHighlighted: highlightedCommentId == reply.id,
                                                    navigateToParent: true
                                                )
                                                .id(reply.id)
                                                .padding(.leading, 32)
                                                .padding(.vertical, 8)
                                                
                                                Divider().padding(.leading, 32)
                                            }
                                            // Replies button logic
                                            if !isExpanded {
                                                Button(action: {
                                                    expandedComments.insert(comment.id)
                                                    repliesShown[comment.id] = min(3, totalReplies)
                                                }) {
                                                    Text("View \(totalReplies) more repl\(totalReplies == 1 ? "y" : "ies")")
                                                        .appTextStyle(.secondary)
                                                        .foregroundColor(.blue)
                                                        .padding(.leading, 44)
                                                        .padding(.top, 8)
                                                }
                                            } else if toShow < totalReplies {
                                                Button(action: {
                                                    repliesShown[comment.id] = min(toShow + 3, totalReplies)
                                                }) {
                                                    Text("Show more replies")
                                                        .appTextStyle(.secondary)
                                                        .foregroundColor(.blue)
                                                        .padding(.leading, 44)
                                                        .padding(.top, 8)
                                                }
                                            }
                                        }
                                    }
                                    // Scroll-to-bottom anchor
                                    Color.clear.frame(height: 1).id("BottomAnchor")
                                }
                                .padding(.horizontal, 16)
                                .padding(.top, 8)
                                .padding(.bottom, 8)
                            }
                        }
                        .background(Color(.systemBackground).opacity(0.98))
                    }
                    .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ScrollToComment"))) { notif in
                        if let targetId = notif.object as? UUID {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                withAnimation {
                                    scrollProxy.scrollTo(targetId, anchor: .center)
                                }
                            }
                        }
                    }
                    // NEW: Scroll to bottom anchor when a bottom-scroll notification is posted
                    .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ScrollToBottomComment"))) { _ in
                        DispatchQueue.main.async {
                            withAnimation {
                                scrollProxy.scrollTo("BottomAnchor", anchor: .bottom)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxHeight: .infinity)
            }
            // Input bar only (no emoji bar)
            // Replying indicator
            if let replyingTo = replyingTo {
                HStack(spacing: 8) {
                    Text("Replying to \(replyingTo.author?.username ?? replyingTo.author?.display_name ?? "user")")
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button(action: {
                        // Cancel reply mode
                        self.replyingTo = nil
                        self.replyParent = nil
                        self.newComment = ""
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .appTextStyle(.body)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 12)
            }

            HStack(alignment: .bottom, spacing: 10) {
                ProfileAvatar.smallTappable(
                    avatarUrl: authViewModel.user?.avatar_url,
                    authorId: AuthService.shared.session?.user.id
                )
                MentionTextField(
                    text: $newComment,
                    placeholder: replyingTo == nil ? "Add a comment for \(review.title ?? "...")" : replyPrefix,
                    axis: .vertical
                )
                .appTextStyle(.body)
                .multilineTextAlignment(.leading)
                .frame(height: 40, alignment: .center)
                .padding(.horizontal, 14)
                .background(Color(.systemGray6))
                .cornerRadius(20)
                .focused($isInputFocused)
                .frame(maxWidth: .infinity)
                Button(action: postComment) {
                    Image(systemName: "paperplane.fill")
                        .appTextStyle(.headline)
                        .foregroundColor(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isPostingComment ? .gray : .blue)
                }
                .disabled(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isPostingComment)
            }
            .contentShape(Rectangle())
            .onTapGesture { isInputFocused = true }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.systemBackground).opacity(0.98))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Color.black.opacity(0.04), radius: 2, x: 0, y: -1)
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear {
                            inputBarHeight = geo.size.height
                        }
                }
            )
            .padding(.bottom, keyboardHeight)
            .animation(.easeOut(duration: 0.2), value: keyboardHeight)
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
        .onTapGesture {
            // Dismiss keyboard when tapping outside the text field
            isInputFocused = false
        }
        .onAppear(perform: subscribeToKeyboardNotifications)
        .onDisappear(perform: unsubscribeFromKeyboardNotifications)
    }

    private func loadComments() {
        isLoading = true
        Task {
            do {
                let loadedComments = try await reviewCommentService.fetchComments(for: review.id.uuidString)
                await MainActor.run {
                    comments = loadedComments
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                }
            }
        }
    }

    private func postComment() {
        let commentText = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !commentText.isEmpty else { return }

        isPostingComment = true
        let parentId: UUID? = replyParent?.id // always reply to top-level

        // Build an optimistic placeholder comment that appears immediately
        let tempId = UUID()
        let currentUserUUID = AuthService.shared.session?.user.id ?? UUID()
        let placeholderComment = ReviewComment(
            id: tempId,
            reviewId: review.id.uuidString,
            authorId: currentUserUUID,
            content: commentText,
            createdAt: Date(),
            parentId: parentId,
            author: authViewModel.profile ?? authViewModel.user,
            mentionedUsers: nil
        )

        // Immediately update UI with animation
        withAnimation(.easeOut) {
            comments.append(placeholderComment)
            commentCount += 1
            if let pid = parentId {
                repliesShown[pid] = (repliesShown[pid] ?? 0) + 1
                expandedComments.insert(pid)
            }
        }

        // Clear input & dismiss keyboard
        newComment = ""
        replyingTo = nil
        replyParent = nil
        isInputFocused = false // Dismiss keyboard

        // Scroll to the bottom so the user sees their new comment
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: NSNotification.Name("ScrollToBottomComment"), object: nil)
        }

        Task {
            do {
                let newCommentObj = try await reviewCommentService.addComment(
                    reviewId: review.id.uuidString,
                    content: commentText,
                    parentId: parentId // Pass parentId for replies (top-level)
                )
                await MainActor.run {
                    // Replace placeholder with actual comment returned from server
                    if let idx = comments.firstIndex(where: { $0.id == tempId }) {
                        comments[idx] = newCommentObj
                    }
                    isPostingComment = false
                }
            } catch {
                // On failure, remove optimistic comment and revert counts
                await MainActor.run {
                    if let idx = comments.firstIndex(where: { $0.id == tempId }) {
                        comments.remove(at: idx)
                        commentCount = max(0, commentCount - 1)
                        if let pid = parentId {
                            repliesShown[pid] = max(0, (repliesShown[pid] ?? 1) - 1)
                        }
                    }
                    isPostingComment = false
                }
            }
        }
    }

    // Keyboard avoidance helpers
    private func subscribeToKeyboardNotifications() {
        keyboardWillShow = NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { notif in
            if let frame = notif.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
                self.keyboardHeight = frame.height - (UIApplication.shared.windows.first?.safeAreaInsets.bottom ?? 0)
            }
        }
        keyboardWillHide = NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { _ in
            self.keyboardHeight = 0
        }
    }
    private func unsubscribeFromKeyboardNotifications() {
        if let willShow = keyboardWillShow {
            NotificationCenter.default.removeObserver(willShow)
        }
        if let willHide = keyboardWillHide {
            NotificationCenter.default.removeObserver(willHide)
        }
    }
} 