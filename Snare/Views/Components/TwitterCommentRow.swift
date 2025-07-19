import SwiftUI
import Foundation
import Supabase

struct TwitterCommentRow: View {
    enum ParentType {
        case review(id: String)
        case discovery(id: String)
    }
    
    let parent: ParentType
    let comment: Codable
    let onReply: () -> Void
    let onDelete: () -> Void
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
    @State private var commentCount = 0

    @EnvironmentObject private var authViewModel: AuthViewModel
    private var reviewCommentService = ReviewCommentService.shared
    private var discoveryCommentService = DiscoveryCommentService.shared
    private let commentLikeService = CommentLikeService.shared
    
    init(parent: ParentType, comment: Codable, onReply: @escaping () -> Void, onDelete: @escaping () -> Void, isHighlighted: Bool = false, navigateToParent: Bool = false) {
        self.parent = parent
        self.comment = comment
        self.onReply = onReply
        self.onDelete = onDelete
        self.isHighlighted = isHighlighted
        self.navigateToParent = navigateToParent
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
    
    @ViewBuilder
    private var parentContentDestination: some View {
        switch parent {
        case .review(let reviewId):
            ParentReviewView(reviewId: reviewId)
        case .discovery(let discoveryId):
            ParentDiscoveryView(discoveryId: discoveryId)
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
            
            HStack(alignment: .top, spacing: 12) {
                // Profile Avatar
                NavigationLink(destination: UserProfileView(userID: authorId ?? UUID())) {
                    ProfileAvatar.small(avatarUrl: author?.avatar_url)
                }
                .buttonStyle(PlainButtonStyle())
                
                // Main content
                VStack(alignment: .leading, spacing: 4) {
                    // Header with ... menu
                    HStack(alignment: .top) {
                        // Tappable header/content area
                        VStack(alignment: .leading, spacing: 3) {
                            commentHeader
                            Text(content)
                                .appTextStyle(.secondary)
                                .foregroundColor(.primary)
                                .padding(.bottom, 4)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if navigateToParent {
                                navigateToParentContent = true
                            } else {
                                navigateToDetail = true
                            }
                        }
                        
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
            .padding(.vertical, 12)
        }
        .background(isHighlighted ? Color.blue.opacity(0.1) : Color.clear)
        .onAppear(perform: loadSocialCounts)
        .confirmationDialog("Options", isPresented: $showActionSheet, titleVisibility: .hidden) {
            if isCurrentUserComment {
                Button("Delete", role: .destructive, action: deleteComment)
            } else {
                Button("Report", action: { showReportSheet = true })
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showReportSheet) {
            // You can replace this with your actual Report Sheet
            Text("Report Sheet for comment \(commentId?.uuidString ?? "")")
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
            Text(author?.displayName ?? author?.username ?? "Unknown")
                .appTextStyle(.secondary)
            Text(timeAgoString(from: createdAt))
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
        }
    }
    
    private var actionButtons: some View {
        HStack(spacing: 0) {
            actionButton(imageName: "message", count: commentCount, action: onReply)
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
        .padding(.top, 8)
    }

    private func actionButton(
        imageName: String,
        count: Int?,
        isToggled: Bool = false,
        action: (() -> Void)? = nil,
        toggledColor: Color = .accentColor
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
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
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
        guard let currentUserId = authViewModel.user?.id, let authorId = authorId else {
            print("[DEBUG] isCurrentUserComment: currentUserId=\(authViewModel.user?.id ?? "nil"), authorId=\(authorId?.uuidString ?? "nil")")
            return false
        }
        let isOwner = currentUserId.lowercased() == authorId.uuidString.lowercased()
        print("[DEBUG] isCurrentUserComment: currentUserId=\(currentUserId), authorId=\(authorId.uuidString), isOwner=\(isOwner)")
        return isOwner
    }

    private func deleteComment() {
        print("[DEBUG] deleteComment called for commentId: \(commentId?.uuidString ?? "nil")")
        Task {
            do {
                guard let commentId = commentId else { 
                    print("[DEBUG] deleteComment: commentId is nil")
                    return 
                }
                print("[DEBUG] deleteComment: Deleting comment \(commentId.uuidString)")
                switch parent {
                case .review:
                    try await reviewCommentService.deleteComment(commentId: commentId)
                    print("[DEBUG] deleteComment: Successfully deleted review comment")
                case .discovery:
                    try await discoveryCommentService.deleteComment(commentId: commentId)
                    print("[DEBUG] deleteComment: Successfully deleted discovery comment")
                }
                await MainActor.run { 
                    print("[DEBUG] deleteComment: Calling onDelete callback")
                    onDelete() 
                }
            } catch {
                print("[DEBUG] Error deleting comment: \(error)")
            }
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
                print("❌ Error toggling repost: \(error.localizedDescription)")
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
                print("Error loading like state: \(error)")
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
            print("Error loading comment count: \(error.localizedDescription)")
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
            print("❌ Error loading repost status: \(error.localizedDescription)")
        }
    }
    
    private func loadRepostCount() async {
        do {
            guard let commentId = commentId else { return }
            let count = try await RepostService.shared.getRepostCount(contentType: .comment, contentId: commentId)
            await MainActor.run { repostCount = count }
        } catch {
            print("❌ Error loading repost count: \(error.localizedDescription)")
        }
    }
}

// MARK: - Helper Views for Parent Content Navigation

struct ParentReviewView: View {
    let reviewId: String
    @State private var review: UserFavorite?
    @State private var isLoading = true
    
    var body: some View {
        VStack {
            if isLoading {
                ProgressView("Loading review...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let review = review {
                ReviewDetailView(favorite: review, profile: review.user)
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 48))
                        .foregroundColor(.orange)
                    Text("Review not found")
                        .font(.title2)
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationBarHidden(true)
        .navigationBarBackButtonHidden(true)
        .onAppear {
            loadReview()
        }
    }
    
    private func loadReview() {
        Task {
            do {
                guard let reviewUUID = UUID(uuidString: reviewId) else {
                    print("Error: Invalid review ID format: \(reviewId)")
                    await MainActor.run {
                        self.isLoading = false
                    }
                    return
                }
                let fetchedReview = try await UnifiedReviewService.shared.fetchReviewById(reviewUUID)
                await MainActor.run {
                    self.review = fetchedReview
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                }
                print("Error loading review: \(error)")
            }
        }
    }
}

struct ParentDiscoveryView: View {
    let discoveryId: String
    @State private var discovery: Discovery?
    @State private var isLoading = true
    
    var body: some View {
        VStack {
            if isLoading {
                ProgressView("Loading discovery...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let discovery = discovery {
                DiscoveryDetailView(discovery: discovery, profile: discovery.user)
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 48))
                        .foregroundColor(.orange)
                    Text("Discovery not found")
                        .font(.title2)
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationBarHidden(true)
        .navigationBarBackButtonHidden(true)
        .onAppear {
            loadDiscovery()
        }
    }
    
    private func loadDiscovery() {
        Task {
            do {
                guard let discoveryUUID = UUID(uuidString: discoveryId) else {
                    print("Error: Invalid discovery ID format: \(discoveryId)")
                    await MainActor.run {
                        self.isLoading = false
                    }
                    return
                }
                let discovery = try await DiscoveryService.shared.fetchDiscoveryById(discoveryUUID)
                
                await MainActor.run {
                    self.discovery = discovery
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                }
                print("Error loading discovery: \(error)")
            }
        }
    }
}