import SwiftUI
import Foundation
import Supabase

struct TwitterCommentRow: View {
    enum ParentType: Equatable {
        case review(id: String)
        case discovery(id: String)
        
        static func == (lhs: ParentType, rhs: ParentType) -> Bool {
            switch (lhs, rhs) {
            case (.review(let lhsId), .review(let rhsId)):
                return lhsId == rhsId
            case (.discovery(let lhsId), .discovery(let rhsId)):
                return lhsId == rhsId
            default:
                return false
            }
        }
    }
    
    let parent: ParentType
    let comment: Codable
    let onReply: () -> Void
    let onDelete: () -> Void
    var onUserTapped: (() -> Void)? = nil
    var isHighlighted: Bool = false
    var navigateToParent: Bool = false // New parameter to control navigation behavior

    @State private var showActionSheet = false
    @State private var showReportSheet = false
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var isLoadingLike = false
    @State private var isReposted = false
    @State private var repostCount = 0
    @State private var isLoadingRepost = false
    @State private var showShareSheet = false
    @State private var navigateToDetail = false
    @State private var navigateToParentContent = false
    @State private var navigateToParentComment = false
    @State private var commentCount = 0
    @State private var fetchedReview: UserFavorite?
    @State private var fetchedDiscovery: Discovery?
    @State private var parentComment: Codable?
    @State private var mentionedUsers: [Profile] = []
    @State private var showTemporaryHighlight: Bool = false

    @EnvironmentObject private var authViewModel: AuthViewModel
    private var reviewCommentService = ReviewCommentService.shared
    private var discoveryCommentService = DiscoveryCommentService.shared
    private let commentLikeService = CommentLikeService.shared
    
    init(parent: ParentType, comment: Codable, onReply: @escaping () -> Void, onDelete: @escaping () -> Void, onUserTapped: (() -> Void)? = nil, isHighlighted: Bool = false, navigateToParent: Bool = false, mentionedUsers: [Profile] = []) {
        self.parent = parent
        self.comment = comment
        self.onReply = onReply
        self.onDelete = onDelete
        self.onUserTapped = onUserTapped
        self.isHighlighted = isHighlighted
        self.navigateToParent = navigateToParent
        self._mentionedUsers = State(initialValue: mentionedUsers)
    }
    
    private var commentId: UUID? {
        if let reviewComment = comment as? ReviewComment { return reviewComment.id }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.id }
        return nil
    }
    
    private var author: Profile? {
        if let reviewComment = comment as? ReviewComment { return reviewComment.author }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.author }
        return nil
    }

    private var content: String {
        if let reviewComment = comment as? ReviewComment { return reviewComment.content }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.content }
        return ""
    }
    
    private var createdAt: Date {
        if let reviewComment = comment as? ReviewComment { return reviewComment.createdAt }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.createdAt }
        return Date()
    }

    private var authorId: UUID? {
        if let reviewComment = comment as? ReviewComment { return reviewComment.authorId }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.authorId }
        return nil
    }
    
    private var parentId: UUID? {
        if let reviewComment = comment as? ReviewComment { return reviewComment.parentId }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.parentId }
        return nil
    }
    
    private var isReviewComment: Bool {
        switch parent {
        case .review: return true
        case .discovery: return false
        }
    }
    
    @ViewBuilder
    private var parentContentDestination: some View {
        switch parent {
        case .review(let reviewId):
            if let review = fetchedReview {
                ReviewDetailView(favorite: review, profile: review.user, targetCommentId: nil)
            } else {
                VStack {
                    ProgressView()
                    Text("Loading review...")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onAppear {
                    Task {
                        await fetchReview(reviewId: reviewId)
                    }
                }
            }
        case .discovery(let discoveryId):
            if let discovery = fetchedDiscovery {
                DiscoveryDetailView(discovery: discovery, profile: discovery.user, targetCommentId: nil)
            } else {
                VStack {
                    ProgressView()
                    Text("Loading discovery...")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onAppear {
                    Task {
                        await fetchDiscovery(discoveryId: discoveryId)
                    }
                }
            }
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Programmatic navigation link for comment detail
            NavigationLink(destination: CommentDetailView(comment: comment, parent: parent), isActive: $navigateToDetail) {
                EmptyView()
            }
            
            // Programmatic navigation link for parent content
            NavigationLink(destination: parentContentDestination, isActive: $navigateToParentContent) {
                EmptyView()
            }
            
            // Programmatic navigation link for parent comment
            if let parentComment = parentComment {
                NavigationLink(destination: CommentDetailView(comment: parentComment, parent: parent), isActive: $navigateToParentComment) {
                    EmptyView()
                }
            }
            
            HStack(alignment: .top, spacing: 12) {
                // Profile Avatar
                if let authorId = authorId {
                    if let onUserTapped = onUserTapped {
                        // Use callback when provided (for fullScreenCover contexts)
                        Button(action: onUserTapped) {
                            ProfileAvatar.small(avatarUrl: author?.avatar_url)
                        }
                        .buttonStyle(PlainButtonStyle())
                    } else {
                        // Use NavigationLink when no callback provided (for normal navigation contexts)
                        NavigationLink(destination: ProfileNavigationHelper.profileView(for: authorId)) {
                            ProfileAvatar.small(avatarUrl: author?.avatar_url)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                } else if let author = author, let authorUUID = UUID(uuidString: author.id) {
                    // Fallback: try to create UUID from author.id if authorId is nil
                    if let onUserTapped = onUserTapped {
                        // Use callback when provided (for fullScreenCover contexts)
                        Button(action: onUserTapped) {
                            ProfileAvatar.small(avatarUrl: author.avatar_url)
                        }
                        .buttonStyle(PlainButtonStyle())
                    } else {
                        // Use NavigationLink when no callback provided (for normal navigation contexts)
                        NavigationLink(destination: ProfileNavigationHelper.profileView(for: authorUUID)) {
                            ProfileAvatar.small(avatarUrl: author.avatar_url)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                } else {
                    ProfileAvatar.small(avatarUrl: author?.avatar_url)
                }
                
                // Main content
                VStack(alignment: .leading, spacing: 2) {
                    // Header with ... menu
                    HStack(alignment: .top) {
                        // Tappable header/content area
                        VStack(alignment: .leading, spacing: 3) {
                            commentHeader
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if navigateToParent {
                                        if let parentId = parentId {
                                            // Navigate to parent comment if it exists
                                            Task {
                                                await fetchParentComment(parentId: parentId)
                                                await MainActor.run {
                                                    navigateToParentComment = true
                                                }
                                            }
                                        } else {
                                            // Navigate to original post if no parent comment
                                            navigateToParentContent = true
                                        }
                                    } else {
                                        navigateToDetail = true
                                    }
                                }
                            SimpleMentionText(
                                text: content,
                                mentionedUsers: mentionedUsers
                            ) { username in
                                handleMentionTap(username: username)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        
                        // Three-dot menu button
                        Button(action: { showActionSheet = true }) {
                            Image(systemName: "ellipsis")
                                .appTextStyle(.secondary)
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 4)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    
                    // Action buttons
                    actionButtons
                }
            }
            .padding(.vertical, showTemporaryHighlight ? 12 : (isHighlighted ? 8 : 2))
            .padding(.horizontal, showTemporaryHighlight ? 12 : (isHighlighted ? 8 : 0))
            
        }
        
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(showTemporaryHighlight ? Color.blue.opacity(0.25) : (isHighlighted ? Color.blue.opacity(0.15) : Color.clear))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(showTemporaryHighlight ? Color.blue.opacity(0.5) : (isHighlighted ? Color.blue.opacity(0.3) : Color.clear), lineWidth: showTemporaryHighlight ? 2 : 1)
                )
        )
        .scaleEffect(showTemporaryHighlight ? 1.03 : (isHighlighted ? 1.02 : 1.0))
        .animation(.easeInOut(duration: 0.3), value: isHighlighted)
        .onAppear {
            loadSocialCounts()
            
            // Show temporary highlight for notification navigation
            if isHighlighted {
                showTemporaryHighlight = true
                // Fade out the temporary highlight after 3 seconds
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                    showTemporaryHighlight = false
                }
            }
        }
        .onChange(of: isHighlighted) { highlighted in
            if highlighted {
                showTemporaryHighlight = true
                // Fade out the temporary highlight after 3 seconds
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                    showTemporaryHighlight = false
                }
            }
        }
        .confirmationDialog("Options", isPresented: $showActionSheet, titleVisibility: .hidden) {
            if isCurrentUserComment {
                Button("Delete", role: .destructive, action: deleteComment)
            } else {
                Button("Report", action: { showReportSheet = true })
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showReportSheet) {
            ReportCommentSheet(
                comment: comment,
                parentType: {
                    switch parent {
                    case .review(let id): return .review(id: id)
                    case .discovery(let id): return .discovery(id: id)
                    }
                }(),
                onDismiss: {
                    showReportSheet = false
                }
            )
        }
        .sheet(isPresented: $showShareSheet) {
            shareSheetView
        }
    }
    
    
    private var shareSheetView: some View {
        NavigationView {
            VStack {
                Text("Share Comment")
                    .font(.headline)
                    .padding()
                
                shareButton
                
                Spacer()
            }
            .navigationTitle("Share")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
    
    private var shareButton: some View {
        Group {
            if let commentId = commentId {
                let url = URL(string: "https://trysnare.com/comment/\(commentId.uuidString)")!
                let shareText = "\"\(content)\" by \(author?.displayName ?? "a user") on Snare"
                
                ShareLink(item: shareText, subject: Text("Comment from Snare"), message: Text("Check out this comment!")) {
                    HStack {
                        Image(systemName: "square.and.arrow.up")
                        Text("Share")
                    }
                    .padding()
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(8)
                }
            } else {
                Text("Unable to share")
                    .foregroundColor(.secondary)
            }
        }
    }
    
    private var commentHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if let author = author, let authorId = authorId {
                NavigationLink(destination: ProfileNavigationHelper.profileView(for: authorId)) {
                    Text(author.displayName ?? author.username ?? "Unknown")
                        .appTextStyle(.secondary)
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                Text(author?.displayName ?? author?.username ?? "Unknown")
                    .appTextStyle(.secondary)
            }
            Text(timeAgoString(from: createdAt))
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
        }
    }
    
    private var actionButtons: some View {
        HStack(spacing: 0) {
            actionButton(imageName: "message", count: commentCount, action: onReply, isFirst: true)
            Spacer()
                            actionButton(imageName: "arrow.triangle.2.circlepath", count: repostCount, isToggled: isReposted, action: toggleRepost, toggledColor: .blue)
            Spacer()
            actionButton(imageName: isLiked ? "heart.fill" : "heart", count: likeCount, isToggled: isLiked, action: toggleLike, toggledColor: .red)
            Spacer()
            actionButton(imageName: "square.and.arrow.up", count: nil) {
                showShareSheet = true
            }
        }
        .appTextStyle(.secondary)
        .foregroundColor(.secondary)
    }

    private func actionButton(
        imageName: String,
        count: Int?,
        isToggled: Bool = false,
        action: (() -> Void)? = nil,
        toggledColor: Color = .accentColor,
        isFirst: Bool = false
    ) -> some View {
        Button(action: { action?() }) {
            HStack(spacing: 6) {
                Image(systemName: imageName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(isToggled ? toggledColor : .secondary)
                if let count = count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(isToggled ? toggledColor : .secondary)
                }
            }
            // Increase tappable area for easier interaction
            // First button (comment) has no left padding to align with text
            .padding(.leading, isFirst ? 0 : 14)
            .padding(.trailing, 14)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.clear, lineWidth: 1)
                    )
            )
            .contentShape(Rectangle())
            .scaleEffect(1.0)
            .animation(.easeInOut(duration: 0.1), value: isToggled)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var isCurrentUserComment: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id.uuidString, let authorId = authorId else {
            return false
        }
        // Convert both to lowercase strings for case-insensitive comparison
        let currentUserIdLower = currentUserId.lowercased()
        let authorIdLower = authorId.uuidString.lowercased()
        let isOwner = currentUserIdLower == authorIdLower
        return isOwner
    }

    // Use a static set to track comments being deleted to prevent duplicates
    private static var deletingComments = Set<UUID>()
    
    private func deleteComment() {
        
        // Prevent duplicate deletions by checking if we're already deleting
        guard let commentId = commentId else { 
            return 
        }
        
        guard !Self.deletingComments.contains(commentId) else {
            return
        }
        
        Self.deletingComments.insert(commentId)
        
        Task {
            do {
                switch parent {
                case .review:
                    try await reviewCommentService.deleteComment(commentId: commentId)
                case .discovery:
                    try await discoveryCommentService.deleteComment(commentId: commentId)
                }
                await MainActor.run { 
                    onDelete() 
                    // Remove from deleting set after successful deletion
                    Self.deletingComments.remove(commentId)
                }
            } catch {
                await MainActor.run {
                    // Remove from deleting set on error
                    Self.deletingComments.remove(commentId)
                }
            }
        }
    }

    private func fetchParentComment(parentId: UUID) async {
        do {
            switch parent {
            case .review:
                if let reviewComment = comment as? ReviewComment {
                    let allComments = try await reviewCommentService.fetchComments(for: reviewComment.reviewId)
                    if let parentComment = allComments.first(where: { $0.id == parentId }) {
                        await MainActor.run {
                            self.parentComment = parentComment
                        }
                    }
                }
            case .discovery:
                if let discoveryComment = comment as? DiscoveryComment {
                    let allComments = try await discoveryCommentService.fetchComments(for: discoveryComment.discoveryId)
                    if let parentComment = allComments.first(where: { $0.id == parentId }) {
                        await MainActor.run {
                            self.parentComment = parentComment
                        }
                    }
                }
            }
        } catch {
        }
    }
    
    private func toggleRepost() {
        guard !isLoadingRepost else { return }
        isLoadingRepost = true
        
        let wasReposted = isReposted
        
        // Optimistic UI update
        isReposted.toggle()
        repostCount += isReposted ? 1 : -1
        
        Task {
            do {
                guard let commentId = commentId else { return }
                
                if wasReposted {
                    try await RepostService.shared.deleteRepost(contentType: .comment, contentId: commentId)
                } else {
                    try await RepostService.shared.createRepost(contentType: .comment, contentId: commentId)
                }
                
                // Refresh data after operation
                await loadRepostStatus()
                await loadRepostCount()
                
                await MainActor.run { isLoadingRepost = false }
            } catch {
                // Revert on error
                await MainActor.run {
                    isReposted = wasReposted
                    repostCount += wasReposted ? 1 : -1
                    isLoadingRepost = false
                }
            }
        }
    }

    private func toggleLike() {
        guard let commentId = commentId, !isLoadingLike else { return }
        // Optimistic UI update
        let previousLiked = isLiked
        let delta = previousLiked ? -1 : 1
        isLiked.toggle()
        likeCount += delta
        isLoadingLike = true

        Task {
            do {
                if previousLiked {
                    try await commentLikeService.unlikeComment(commentId)
                } else {
                    try await commentLikeService.likeComment(commentId)
                }
            } catch {
                // Revert on failure
                await MainActor.run {
                    self.isLiked = previousLiked
                    self.likeCount -= delta
                }
            }
            await MainActor.run { self.isLoadingLike = false }
        }
    }
    
    private func getLikeCount() async throws -> Int {
        guard let commentId = commentId else { return 0 }
        return try await commentLikeService.getLikeCount(for: commentId)
    }
    
    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    private func loadSocialCounts() {
        Task {
            await loadLikeState()
            await loadCommentCount()
            await loadRepostStatus()
            await loadRepostCount()
        }
    }

    private func loadLikeState() {
        Task {
            do {
                guard let commentId = commentId else { return }
                async let likedResult = commentLikeService.hasLikedComment(commentId)
                async let countResult = commentLikeService.getLikeCount(for: commentId)
                let (liked, count) = await (try likedResult, try countResult)
                await MainActor.run {
                    self.isLiked = liked
                    self.likeCount = count
                }
            } catch {
            }
        }
    }

    private func loadCommentCount() async {
        guard let commentId = commentId else { return }
        do {
            let count: Int
            switch parent {
            case .review:
                count = try await reviewCommentService.getReplyCount(for: commentId)
            case .discovery:
                count = try await discoveryCommentService.getReplyCount(for: commentId)
            }
            await MainActor.run {
                self.commentCount = count
            }
        } catch {
            await MainActor.run {
                self.commentCount = 0
            }
        }
    }
    
    private func loadRepostStatus() async {
        do {
            guard let commentId = commentId else { return }
            let reposted = try await RepostService.shared.hasReposted(contentType: .comment, contentId: commentId)
            await MainActor.run { isReposted = reposted }
        } catch {
        }
    }
    
    private func loadRepostCount() async {
        do {
            guard let commentId = commentId else { return }
            let count = try await RepostService.shared.getRepostCount(contentType: .comment, contentId: commentId)
            await MainActor.run { repostCount = count }
        } catch {
        }
    }
    
    private func fetchReview(reviewId: String) async {
        do {
            guard let uuid = UUID(uuidString: reviewId) else { return }
            let review = try await UnifiedReviewService.shared.fetchReviewById(uuid)
            await MainActor.run {
                self.fetchedReview = review
            }
        } catch {
        }
    }
    
    private func fetchDiscovery(discoveryId: String) async {
        do {
            guard let uuid = UUID(uuidString: discoveryId) else { return }
            let discovery = try await DiscoveryService.shared.fetchDiscoveryById(uuid)
            await MainActor.run {
                self.fetchedDiscovery = discovery
            }
        } catch {
        }
    }
    
    private func handleMentionTap(username: String) {
        
        // Strip the @ symbol from the username for lookup
        let cleanUsername = username.hasPrefix("@") ? String(username.dropFirst()) : username
        
        // Find the mentioned user and navigate to their profile
        if let mentionedUser = mentionedUsers.first(where: { $0.username == cleanUsername }) {
            
            // Use DeepLinkService for navigation - this is the correct approach for this app
            if let userId = UUID(uuidString: mentionedUser.id) {
                
                // Use the new navigation method that handles sheet presentation conflicts
                DeepLinkService.shared.navigateToProfile(userId: userId)
                
            } else {
            }
        } else {
        }
    }
}

