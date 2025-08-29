import SwiftUI
import Kingfisher

struct RepostRowView: View {
    let repost: Repost
    @State private var showContentDetail = false
    @State private var showCommentDetail = false
    @State private var showReviewDetail = false
    @State private var showDiscoveryDetail = false
    
    // Social interaction state
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var isReposted = false
    @State private var repostCount = 0
    @State private var isLoadingLike = false
    @State private var isLoadingRepost = false
    @State private var showShareSheet = false
    
    // Services
    @StateObject private var commentLikeService = CommentLikeService.shared
    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @StateObject private var discoveryCommentService = DiscoveryCommentService.shared
    @StateObject private var socialStateManager = SocialStateManager.shared
    
    // Check if this is a self-repost
    private var isSelfRepost: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id else { return false }
        return repost.userId == currentUserId && originalAuthorProfile?.id.lowercased() == currentUserId.uuidString.lowercased()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Repost header (like X/Twitter) - consistent for all reposts
            HStack(spacing: 8) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.blue)
                
                if let reposter = repost.user {
                    // Convert the String ID to a UUID for the navigation helper
                    if let userId = UUID(uuidString: reposter.id) {
                        NavigationLink(destination: ProfileNavigationHelper.profileView(for: userId)) {
                            Text(repostHeaderText)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                    }
                } else {
                    Text(repostHeaderText)
                }
                
                Spacer()
                
                // Add timestamp for repost action
                Text(timeAgoString(from: repost.createdAt))
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 0)
            .padding(.vertical, 8)
            
            // Original content container - always show original content consistently
            HStack(alignment: .top, spacing: 12) {
                // Always show original author's profile picture
                originalAuthorAvatar
                
                VStack(alignment: .leading, spacing: 6) {
                    // Always show original author info
                    originalAuthorInfo
                    
                    // Original content
                    originalContent
                    
                    // Original timestamp
                    Text(timeAgoString(from: originalContentDate))
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                    
                    // Action buttons
                    socialActionsBar
                }
                
                Spacer()
            }
            .padding(.top, 4)
            .contentShape(Rectangle())
            .onTapGesture {
                navigateToOriginalContent()
            }
        }
        .padding(.vertical, 12) // Consistent vertical padding with other components
        .onAppear {
            loadSocialData()
        }
        .onReceive(socialStateManager.reviewStatePublisher(for: repost.content?.id.uuidString ?? "")) { state in
            // Update local state from social state manager for reviews
            likeCount = state.likeCount
            commentCount = state.commentCount
            isLiked = state.isLiked
            isReposted = state.isReposted
            repostCount = state.repostCount
        }
        .onReceive(socialStateManager.discoveryStatePublisher(for: repost.discovery?.id.uuidString ?? "")) { state in
            // Update local state from social state manager for discoveries
            likeCount = state.likeCount
            commentCount = state.commentCount
            isLiked = state.isLiked
            isReposted = state.isReposted
            repostCount = state.repostCount
        }
        .fullScreenCover(isPresented: $showCommentDetail) {
            NavigationView {
                if let comment = repost.comment {
                    CommentDetailView(comment: comment, parent: getParentType(for: comment))
                } else if let discoveryComment = repost.discoveryComment {
                    CommentDetailView(comment: discoveryComment, parent: getParentType(for: discoveryComment))
                }
            }
        }
        .fullScreenCover(isPresented: $showReviewDetail) {
            NavigationView {
                if let content = repost.content {
                    ReviewDetailView(favorite: content, profile: content.user, targetCommentId: nil)
                }
            }
        }
        .fullScreenCover(isPresented: $showDiscoveryDetail) {
            NavigationView {
                if let discovery = repost.discovery {
                    DiscoveryDetailView(discovery: discovery, profile: discovery.user, targetCommentId: nil)
                }
            }
        }
        .sheet(isPresented: $showShareSheet) {
            Group {
                switch repost.contentType {
                case .review:
                    if let content = repost.content {
                        NativeShareSheet(
                            favorite: content,
                            profile: content.user,
                            onDismiss: {
                                showShareSheet = false
                            },
                            onShareToDMs: { recipient in
                                // Handle DM sharing for reposts if needed
                            }
                        )
                        .presentationDetents([.fraction(0.35), .medium, .large])
                        .presentationDragIndicator(.hidden)
                    }
                case .discovery:
                    if let discovery = repost.discovery {
                        DiscoveryShareSheet(
                            discovery: discovery,
                            onDismiss: {
                                showShareSheet = false
                            }
                        )
                    }
                case .comment:
                    // For comments, we'll use a simple share sheet for now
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
            }
        }
    }
    
    private var repostHeaderText: String {
        guard let currentUserId = AuthService.shared.session?.user.id else {
            let name = repost.user?.displayName ?? repost.user?.username ?? "Someone"
            return "\(name) reposted"
        }
        if repost.userId == currentUserId {
            return "You reposted"
        }
        let name = repost.user?.displayName ?? repost.user?.username ?? "Someone"
        return "\(name) reposted"
    }
    
    // MARK: - Action Buttons
    
    private var socialActionsBar: some View {
        HStack(spacing: 0) {
            actionButton(systemName: "message", count: commentCount) {
                navigateToOriginalContent()
            }
            Spacer()
            actionButton(systemName: "arrow.triangle.2.circlepath", count: repostCount, isLiked: isReposted, action: toggleRepost, toggledColor: .blue, isLoading: isLoadingRepost)
            Spacer()
            actionButton(systemName: "heart", count: likeCount, isLiked: isLiked, action: toggleLike, isLoading: isLoadingLike)
            Spacer()
            actionButton(systemName: "square.and.arrow.up", count: 0) {
                showShareSheet = true
            }
        }
        .font(.system(size: 14))
        .foregroundColor(.secondary)
        .padding(.top, 8)
    }
    
    private func actionButton(systemName: String, count: Int, isLiked: Bool = false, action: @escaping () -> Void, toggledColor: Color = .red, isLoading: Bool = false) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if isLoading {
                    ProgressView()
                        .scaleEffect(0.8)
                        .frame(width: 18, height: 18)
                } else {
                    Image(systemName: getIconName(systemName: systemName, isLiked: isLiked))
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(isLiked ? toggledColor : .secondary)
                }
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(isLiked ? toggledColor : .secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.clear, lineWidth: 1)
                    )
            )
            .contentShape(Rectangle())
            .scaleEffect(1.0)
            .animation(.easeInOut(duration: 0.1), value: isLiked)
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(isLoading)
    }
    
    private func getIconName(systemName: String, isLiked: Bool) -> String {
        switch systemName {
        case "heart":
            return isLiked ? "heart.fill" : "heart"
        case "arrow.triangle.2.circlepath":
            return "arrow.triangle.2.circlepath"
        default:
            return systemName + (isLiked ? ".fill" : "")
        }
    }
    
    // MARK: - Social Data Loading
    
    private func loadSocialData() {
        Task {
            await loadLikeStatus()
            await loadLikeCount()
            await loadCommentCount()
            await loadRepostStatus()
            await loadRepostCount()
        }
    }
    
    private func loadLikeStatus() async {
        do {
            let contentId = getContentId()
            let liked = try await getLikeStatus(for: contentId)
            await MainActor.run { isLiked = liked }
        } catch {
        }
    }
    
    private func loadLikeCount() async {
        do {
            let contentId = getContentId()
            let count = try await getLikeCount(for: contentId)
            await MainActor.run { likeCount = count }
        } catch {
        }
    }
    
    private func loadCommentCount() async {
        do {
            let contentId = getContentId()
            let count = try await getCommentCount(for: contentId)
            await MainActor.run { 
                commentCount = count
                // Update social state manager
                switch repost.contentType {
                case .review:
                    socialStateManager.updateReviewCommentCount(for: contentId.uuidString, commentCount: count)
                case .discovery:
                    socialStateManager.updateDiscoveryCommentCount(for: contentId.uuidString, commentCount: count)
                case .comment:
                    // Comments don't have comment counts on themselves
                    break
                }
            }
        } catch {
        }
    }
    
    private func loadRepostStatus() async {
        do {
            let contentId = getContentId()
            let reposted = try await RepostService.shared.hasReposted(contentType: repost.contentType, contentId: contentId)
            await MainActor.run { isReposted = reposted }
        } catch {
        }
    }
    
    private func loadRepostCount() async {
        do {
            let contentId = getContentId()
            let count = try await RepostService.shared.getRepostCount(contentType: repost.contentType, contentId: contentId)
            await MainActor.run { repostCount = count }
        } catch {
        }
    }
    
    // MARK: - Social Actions
    
    private func toggleLike() {
        guard !isLoadingLike else { return }
        isLoadingLike = true
        
        let wasLiked = isLiked
        let delta = wasLiked ? -1 : 1
        
        // Optimistic UI update
        isLiked.toggle()
        likeCount += delta
        
        Task {
            do {
                let contentId = getContentId()
                if wasLiked {
                    try await unlikeContent(contentId)
                } else {
                    try await likeContent(contentId)
                }
                
                // Refresh data after operation
                await loadLikeStatus()
                await loadLikeCount()
                
                await MainActor.run { 
                    isLoadingLike = false
                    // Update social state manager
                    let contentId = getContentId()
                    switch repost.contentType {
                    case .review:
                        socialStateManager.updateReviewLikeState(
                            for: contentId.uuidString,
                            isLiked: isLiked,
                            likeCount: likeCount
                        )
                    case .discovery:
                        socialStateManager.updateDiscoveryLikeState(
                            for: contentId.uuidString,
                            isLiked: isLiked,
                            likeCount: likeCount
                        )
                    case .comment:
                        socialStateManager.updateCommentLikeState(
                            for: contentId.uuidString,
                            isLiked: isLiked,
                            likeCount: likeCount
                        )
                    }
                }
            } catch {
                // Revert on error
                await MainActor.run {
                    isLiked = wasLiked
                    likeCount -= delta
                    isLoadingLike = false
                }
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
                let contentId = getContentId()
                
                if wasReposted {
                    try await RepostService.shared.deleteRepost(contentType: repost.contentType, contentId: contentId)
                } else {
                    try await RepostService.shared.createRepost(contentType: repost.contentType, contentId: contentId)
                }
                
                // Refresh data after operation
                await loadRepostStatus()
                await loadRepostCount()
                
                await MainActor.run { 
                    isLoadingRepost = false
                    // Update social state manager
                    let contentId = getContentId()
                    switch repost.contentType {
                    case .review:
                        socialStateManager.updateReviewRepostState(
                            for: contentId.uuidString,
                            isReposted: isReposted,
                            repostCount: repostCount
                        )
                    case .discovery:
                        socialStateManager.updateDiscoveryRepostState(
                            for: contentId.uuidString,
                            isReposted: isReposted,
                            repostCount: repostCount
                        )
                    case .comment:
                        // Comments don't have repost functionality yet
                        break
                    }
                }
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
    
    // MARK: - Helper Functions
    
    private func getContentId() -> UUID {
        return repost.contentId
    }
    
    private func getLikeStatus(for contentId: UUID) async throws -> Bool {
        switch repost.contentType {
        case .review:
            return try await SupabaseService.shared.hasLikedReview(contentId.uuidString)
        case .discovery:
            return try await DiscoveryService.shared.hasLikedDiscovery(contentId.uuidString)
        case .comment:
            return try await commentLikeService.hasLikedComment(contentId)
        }
    }
    
    private func getLikeCount(for contentId: UUID) async throws -> Int {
        switch repost.contentType {
        case .review:
            return try await SupabaseService.shared.getLikeCount(for: contentId.uuidString)
        case .discovery:
            return try await DiscoveryService.shared.getLikeCount(for: contentId.uuidString)
        case .comment:
            return try await commentLikeService.getLikeCount(for: contentId)
        }
    }
    
    private func getCommentCount(for contentId: UUID) async throws -> Int {
        switch repost.contentType {
        case .review:
            return try await reviewCommentService.getCommentCount(for: contentId.uuidString)
        case .discovery:
            return try await discoveryCommentService.getCommentCount(for: contentId.uuidString)
        case .comment:
            // For comments, get reply count
            if let comment = repost.comment {
                return try await reviewCommentService.getReplyCount(for: comment.id)
            } else if let discoveryComment = repost.discoveryComment {
                return try await discoveryCommentService.getReplyCount(for: discoveryComment.id)
            }
            return 0
        }
    }
    
    private func likeContent(_ contentId: UUID) async throws {
        switch repost.contentType {
        case .review:
            try await SupabaseService.shared.likeReview(contentId.uuidString)
        case .discovery:
            try await DiscoveryService.shared.likeDiscovery(contentId.uuidString)
        case .comment:
            try await commentLikeService.likeComment(contentId)
        }
    }
    
    private func unlikeContent(_ contentId: UUID) async throws {
        switch repost.contentType {
        case .review:
            try await SupabaseService.shared.unlikeReview(contentId.uuidString)
        case .discovery:
            try await DiscoveryService.shared.unlikeDiscovery(contentId.uuidString)
        case .comment:
            try await commentLikeService.unlikeComment(contentId)
        }
    }
    
    private var shareSheetView: some View {
        NavigationView {
            VStack {
                Text("Share Repost")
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
            let shareText = getShareText()
            
            ShareLink(item: shareText, subject: Text("Repost from Snare"), message: Text("Check out this repost!")) {
                HStack {
                    Image(systemName: "square.and.arrow.up")
                    Text("Share")
                }
                .padding()
                .background(Color.blue)
                .foregroundColor(.white)
                .cornerRadius(8)
            }
        }
    }
    
    private func getShareText() -> String {
        switch repost.contentType {
        case .review:
            if let content = repost.content {
                return "Check out this review: \(content.title ?? "Review")"
            }
        case .discovery:
            if let discovery = repost.discovery {
                return "Check out this discovery: \(discovery.title ?? "Discovery")"
            }
        case .comment:
            if let comment = repost.comment {
                return "Check out this comment: \(comment.content)"
            } else if let discoveryComment = repost.discoveryComment {
                return "Check out this comment: \(discoveryComment.content)"
            }
        }
        return "Check out this repost!"
    }
    
    // MARK: - Computed Properties
    
    @ViewBuilder
    private var originalAuthorAvatar: some View {
        if let profile = originalAuthorProfile, let userID = UUID(uuidString: profile.id) {
            NavigationLink(destination: ProfileNavigationHelper.profileView(for: userID)) {
                ProfileAvatar(avatarUrl: profile.avatar_url, size: 40)
            }
            .buttonStyle(PlainButtonStyle())
        } else {
            // Fallback: use repost.userId for navigation even when profile object is nil
            NavigationLink(destination: ProfileNavigationHelper.profileView(for: repost.userId)) {
                ProfileAvatar(avatarUrl: nil, size: 40)
            }
            .buttonStyle(PlainButtonStyle())
        }
    }
    
    @ViewBuilder
    private var originalAuthorInfo: some View {
        HStack(alignment: .top, spacing: 0) {
            if let profile = originalAuthorProfile, let userID = UUID(uuidString: profile.id) {
                NavigationLink(destination: ProfileNavigationHelper.profileView(for: userID)) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(originalAuthorName)
                            .appTextStyle(.secondary)
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)
                        
                        if let username = originalAuthorUsername {
                            Text("@\(username)")
                                .appTextStyle(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                .buttonStyle(PlainButtonStyle())
            } else {
                // Fallback: use repost.userId for navigation even when profile object is nil
                NavigationLink(destination: ProfileNavigationHelper.profileView(for: repost.userId)) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(originalAuthorName)
                            .appTextStyle(.secondary)
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)
                        
                        if let username = originalAuthorUsername {
                            Text("@\(username)")
                                .appTextStyle(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .buttonStyle(PlainButtonStyle())
            }
            
            Spacer()
        }
    }
    
    @ViewBuilder
    private var originalContent: some View {
        switch repost.contentType {
        case .review:
            if let content = repost.content {
                VStack(alignment: .leading, spacing: 6) {
                    // Title with better styling
                    if let title = content.title, !title.isEmpty {
                        Text(title)
                            .appTextStyle(.body)
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)
                            .lineLimit(2)
                    }
                    
                    // Review text with better formatting
                    if let review = content.review, !review.isEmpty {
                        Text(review)
                            .appTextStyle(.secondary)
                            .foregroundColor(.primary)
                            .lineLimit(4)
                            .multilineTextAlignment(.leading)
                    }
                    
                    // Star rating display
                    if let rating = content.rating, rating > 0 {
                        HStack(spacing: 2) {
                            ForEach(1...5, id: \.self) { star in
                                Image(systemName: star <= Int(round(rating)) ? "star.fill" : "star")
                                    .font(.system(size: 12))
                                    .foregroundColor(.yellow)
                            }
                        }
                        .padding(.top, 2)
                    }
                    
                    // Music artwork for reviews - clickable to navigate to review details
                    if content.itemType == "song", let song = content.toSong() {
                        Button(action: {
                            showReviewDetail = true
                        }) {
                            MusicArtworkView(song: song)
                                .frame(maxWidth: .infinity)
                                .aspectRatio(1, contentMode: .fit)
                                .clipped()
                                .cornerRadius(8)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .padding(.top, 4)
                    } else if content.itemType == "album", let album = content.toAlbum() {
                        Button(action: {
                            showReviewDetail = true
                        }) {
                            AlbumArtworkView(
                                albumName: album.title,
                                artistName: album.artist,
                                artworkUrl: album.artworkUrl
                            )
                            .frame(maxWidth: .infinity)
                            .aspectRatio(1, contentMode: .fit)
                            .clipped()
                            .cornerRadius(8)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .padding(.top, 4)
                    }
                }
            } else {
                Text("Review content")
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
                    .italic()
            }
            
        case .discovery:
            if let discovery = repost.discovery {
                VStack(alignment: .leading, spacing: 6) {
                    if let title = discovery.title, !title.isEmpty {
                        Text(title)
                            .appTextStyle(.body)
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)
                            .lineLimit(2)
                    }
                    
                    if let message = discovery.message, !message.isEmpty {
                        Text(message)
                            .appTextStyle(.secondary)
                            .foregroundColor(.primary)
                            .lineLimit(4)
                            .multilineTextAlignment(.leading)
                    }
                    
                    // Music artwork for discoveries - clickable to navigate to discovery details
                    if let song = discovery.toSong() {
                        Button(action: {
                            showDiscoveryDetail = true
                        }) {
                            MusicArtworkView(song: song)
                                .frame(maxWidth: .infinity)
                                .aspectRatio(1, contentMode: .fit)
                                .clipped()
                                .cornerRadius(8)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .padding(.top, 4)
                    }
                }
            } else {
                Text("Discovery content")
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
                    .italic()
            }
            
        case .comment:
            if let comment = repost.comment {
                Text(comment.content)
                    .appTextStyle(.secondary)
                    .foregroundColor(.primary)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
            } else if let discoveryComment = repost.discoveryComment {
                Text(discoveryComment.content)
                    .appTextStyle(.secondary)
                    .foregroundColor(.primary)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
            } else {
                Text("Comment content")
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
                    .italic()
            }
        }
    }
    
    // MARK: - Helper Properties
    
    private var originalAuthorProfile: Profile? {
        switch repost.contentType {
        case .review:
            return repost.content?.user
        case .discovery:
            return repost.discovery?.user
        case .comment:
            return repost.comment?.author ?? repost.discoveryComment?.author
        }
    }
    
    private var originalAuthorName: String {
        if let profile = originalAuthorProfile {
            return profile.displayName ?? profile.username ?? "Unknown User"
        }
        return "Unknown User"
    }
    
    private var originalAuthorUsername: String? {
        return originalAuthorProfile?.username
    }
    
    private var originalContentDate: Date {
        switch repost.contentType {
        case .review:
            return repost.content?.createdAt ?? repost.createdAt
        case .discovery:
            return repost.discovery?.createdAt ?? repost.createdAt
        case .comment:
            return repost.comment?.createdAt ?? repost.discoveryComment?.createdAt ?? repost.createdAt
        }
    }
    

    

    
    // MARK: - Navigation Functions
    
    private func navigateToOriginalContent() {
        switch repost.contentType {
        case .review:
            if repost.content != nil {
                showReviewDetail = true
            }
        case .discovery:
            if repost.discovery != nil {
                showDiscoveryDetail = true
            }
        case .comment:
            if repost.comment != nil || repost.discoveryComment != nil {
                showCommentDetail = true
            }
        }
    }
    
    private func getParentType(for comment: Codable) -> TwitterCommentRow.ParentType {
        if let reviewComment = comment as? ReviewComment {
            return .review(id: reviewComment.reviewId)
        } else if let discoveryComment = comment as? DiscoveryComment {
            return .discovery(id: discoveryComment.discoveryId)
        } else {
            return .review(id: "")
        }
    }
}

// Helper function for time ago string
private func timeAgoString(from date: Date) -> String {
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .abbreviated
    return formatter.localizedString(for: date, relativeTo: Date())
} 
