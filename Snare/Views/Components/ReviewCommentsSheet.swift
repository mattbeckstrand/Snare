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

    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @EnvironmentObject private var authViewModel: AuthViewModel

    private var replyPrefix: String {
        if let replyingTo = replyingTo, let replyParent = replyParent, replyingTo.id != replyParent.id {
            return "@\(replyingTo.author?.username ?? replyingTo.author?.display_name ?? "user") "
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
                        let grouped = Dictionary<UUID?, [ReviewComment]>(grouping: comments, by: { comment in
                            if let pid = comment.parentId, !(pid.uuidString.isEmpty) {
                                return pid
                            } else {
                                return nil
                            }
                        })
                        let topLevel = grouped[nil] ?? []
                        Group {
                            if isLoading {
                                VStack {
                                    Spacer()
                                    ProgressView()
                                    Text("Loading comments...")
                                        .font(.system(size: 14))
                                        .foregroundColor(.secondary)
                                        .padding(.top, 8)
                                    Spacer()
                                }
                            } else if comments.isEmpty {
                                VStack {
                                    Spacer()
                                    Image(systemName: "message")
                                        .font(.system(size: 48))
                                        .foregroundColor(.gray.opacity(0.5))
                                    Text("No comments yet")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.secondary)
                                        .padding(.top, 12)
                                    Text("Be the first to comment!")
                                        .font(.system(size: 14))
                                        .foregroundColor(.secondary)
                                    Spacer()
                                }
                            } else {
                                LazyVStack(spacing: 20) {
                                    ForEach(topLevel) { comment in
                                        IGCommentRowView(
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
                                                if let index = comments.firstIndex(where: { $0.id == comment.id }) {
                                                    comments.remove(at: index)
                                                    commentCount = max(0, commentCount - 1)
                                                }
                                            },
                                            isHighlighted: highlightedCommentId == comment.id
                                        )
                                        .id(comment.id)
                                        if let replies = grouped[comment.id], !replies.isEmpty {
                                            let totalReplies = replies.count
                                            let shown = repliesShown[comment.id] ?? 0
                                            let isExpanded = expandedComments.contains(comment.id)
                                            let toShow = isExpanded ? min(shown, totalReplies) : 0
                                            let visibleReplies = Array(replies.prefix(toShow))
                                            // Replies (single-level only)
                                            ForEach(visibleReplies) { reply in
                                                IGCommentRowView(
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
                                                        if let index = comments.firstIndex(where: { $0.id == reply.id }) {
                                                            comments.remove(at: index)
                                                            commentCount = max(0, commentCount - 1)
                                                        }
                                                    },
                                                    isHighlighted: highlightedCommentId == reply.id
                                                )
                                                .padding(.leading, 32)
                                                .id(reply.id)
                                            }
                                            // Replies button logic
                                            if !isExpanded {
                                                Button(action: {
                                                    expandedComments.insert(comment.id)
                                                    repliesShown[comment.id] = min(9, totalReplies)
                                                }) {
                                                    Text("View \(totalReplies) repl\(totalReplies == 1 ? "y" : "ies")")
                                                        .font(.system(size: 14, weight: .medium))
                                                        .foregroundColor(.blue)
                                                        .padding(.leading, 32)
                                                }
                                            } else if toShow < totalReplies {
                                                Button(action: {
                                                    repliesShown[comment.id] = min(toShow + 9, totalReplies)
                                                }) {
                                                    Text("Show more replies")
                                                        .font(.system(size: 14, weight: .medium))
                                                        .foregroundColor(.blue)
                                                        .padding(.leading, 32)
                                                }
                                            } else if totalReplies > 0 {
                                                Button(action: {
                                                    expandedComments.remove(comment.id)
                                                    repliesShown[comment.id] = 0
                                                }) {
                                                    Text("Hide replies")
                                                        .font(.system(size: 14, weight: .medium))
                                                        .foregroundColor(.blue)
                                                        .padding(.leading, 32)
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
                                    // Use scrollProxy to scroll to the comment
                                    // (Assume scrollProxy is in scope, or refactor to pass it)
                                }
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
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    Button(action: {
                        // Cancel reply mode
                        self.replyingTo = nil
                        self.replyParent = nil
                        self.newComment = ""
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16, weight: .medium))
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
                if let avatarUrl = authViewModel.user?.avatar_url {
                    ProfileAvatar.small(avatarUrl: avatarUrl)
                } else {
                    Circle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(width: 32, height: 32)
                }
                ZStack(alignment: .leading) {
                    if newComment.isEmpty {
                        Text(replyingTo == nil ? "Add a comment for \(review.title ?? "...")" : replyPrefix)
                            .foregroundColor(.secondary)
                            .opacity(0.5)
                            .font(.system(size: 16))
                            .frame(height: 40, alignment: .center)
                            .padding(.horizontal, 14)
                    }
                    TextField("", text: $newComment, axis: .vertical)
                        .font(.system(size: 16))
                        .multilineTextAlignment(.leading)
                        .frame(height: 40, alignment: .center)
                        .padding(.horizontal, 14)
                        .background(Color(.systemGray6))
                        .cornerRadius(20)
                }
                .frame(maxWidth: .infinity)
                Button(action: postComment) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isPostingComment ? .gray : .blue)
                }
                .disabled(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isPostingComment)
            }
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
            let grouped = Dictionary<UUID?, [ReviewComment]>(grouping: comments, by: { comment in
                if let pid = comment.parentId, !(pid.uuidString.isEmpty) {
                    return pid
                } else {
                    return nil
                }
            })
            let topLevel = grouped[nil] ?? []
            for comment in topLevel {
                repliesShown[comment.id] = (grouped[comment.id]?.count ?? 0)
            }
            // If targetCommentId is set, expand and scroll to it
            if let targetId = targetCommentId {
                // Wait for comments to load
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    if let reply = comments.first(where: { $0.id == targetId }), let parentId = reply.parentId {
                        expandedComments.insert(parentId)
                        let replies = comments.filter { $0.parentId == parentId }
                        if let idx = replies.firstIndex(where: { $0.id == targetId }) {
                            // Show enough replies to include the target
                            repliesShown[parentId] = min(((idx / 9) + 1) * 9, replies.count)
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
        .onAppear(perform: subscribeToKeyboardNotifications)
        .onDisappear(perform: unsubscribeFromKeyboardNotifications)
    }

    private func loadComments() {
        isLoading = true
        Task {
            do {
                let loadedComments = try await reviewCommentService.fetchComments(for: review.id)
                await MainActor.run {
                    comments = loadedComments
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                }
                print("Error loading comments: \(error)")
            }
        }
    }

    private func postComment() {
        let commentText = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !commentText.isEmpty else { return }

        isPostingComment = true
        let parentId: UUID? = replyParent?.id // always reply to top-level
        let wasReplying = replyingTo != nil
        newComment = ""
        replyingTo = nil
        replyParent = nil

        Task {
            do {
                let newCommentObj = try await reviewCommentService.addComment(
                    reviewId: review.id,
                    content: commentText,
                    parentId: parentId // Pass parentId for replies (top-level)
                )
                await MainActor.run {
                    comments.append(newCommentObj)
                    commentCount += 1
                    // Update repliesShown and auto-expand if this was a reply
                    if let pid = newCommentObj.parentId {
                        repliesShown[pid] = (repliesShown[pid] ?? 0) + 1
                        expandedComments.insert(pid)
                    }
                    isPostingComment = false
                }
                // Scroll to bottom after posting
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    NotificationCenter.default.post(name: NSNotification.Name("ScrollToBottomComment"), object: nil)
                }
            } catch {
                await MainActor.run {
                    isPostingComment = false
                }
                print("Error posting comment: \(error)")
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