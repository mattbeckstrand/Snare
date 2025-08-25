import SwiftUI

struct CommentDetailView: View {
    let comment: Codable
    let parent: TwitterCommentRow.ParentType
    var autoFocus: Bool = false
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel

    // Social state
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var isReposted = false
    @State private var repostCount = 0
    @State private var isLoadingRepost = false
    @State private var showShareSheet = false
    @State private var linkedSong: Song? = nil
    @State private var linkedAlbum: Album? = nil
    @State private var showActionSheet = false
    @State private var showReportSheet = false

    // Inline comments & composer
    // Separate arrays to accommodate both comment types
    @State private var reviewReplies: [ReviewComment] = []
    @State private var discoveryReplies: [DiscoveryComment] = []
    @State private var newReply: String = ""
    @State private var replyTarget: ReviewComment? = nil
    @State private var commentToReplyInSheet: IdentifiableComment?
    @State private var selectedReviewReply: ReviewComment? = nil
    @State private var selectedDiscoveryReply: DiscoveryComment? = nil
    @FocusState private var isInputFocused: Bool
    @State private var isLoadingLike = false



    @StateObject private var supabaseService = SupabaseService.shared
    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @StateObject private var discoveryCommentService = DiscoveryCommentService.shared

    private let commentLikeService = CommentLikeService.shared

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

    var body: some View {
        VStack(spacing: 0) {
            // Custom back button with padding
            HStack {
                FrostedIconButton(systemName: "chevron.left", action: { dismiss() })
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 8)
            
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    commentHeader
                    commentBody
                    commentMetadata
                    socialActionsBar
                    Divider()
                    repliesSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .safeAreaInset(edge: .bottom, content: {
                replyComposerView
            })
        }
        .background(Color(.systemBackground))
        .navigationBarHidden(true)
        .navigationBarBackButtonHidden(true)
        .onTapGesture {
            // Dismiss keyboard when tapping outside the text field
            isInputFocused = false
        }
        .onAppear {
            DeepLinkService.shared.isInSheetContext = true
            
            if let reviewComment = comment as? ReviewComment {
            } else if let discoveryComment = comment as? DiscoveryComment {
            } else {
            }
            
            Task {
                await loadReplies()
                await loadSocialData()
                if autoFocus {
                    // Delay to ensure view hierarchy ready
                    DispatchQueue.main.async {
                        self.isInputFocused = true
                    }
                }
            }
        }
        .onDisappear {
            // Clear sheet context flag
            DeepLinkService.shared.isInSheetContext = false
        }
        .onReceive(DeepLinkService.shared.$shouldDismissCurrentSheet) { shouldDismiss in
            if shouldDismiss {
                DeepLinkService.shared.shouldDismissCurrentSheet = false
                dismiss()
            }
        }
        .swipeToGoBack()
        .confirmationDialog("Options", isPresented: $showActionSheet, titleVisibility: .hidden) {
            if isCurrentUserComment {
                Button("Delete", role: .destructive, action: deleteComment)
            } else {
                Button("Report", action: reportComment)
            }
            Button("Cancel", role: .cancel) {}
        }

        .sheet(isPresented: $showShareSheet) {
            shareSheetView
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
        .sheet(item: $commentToReplyInSheet) { (replyComment: IdentifiableComment) in
            let reviewId: String = {
                switch parent {
                case .review(let id): return id
                case .discovery(let id): return id
                }
            }()
            let dummyReview = UserFavorite(
                id: UUID(uuidString: reviewId) ?? UUID(),
                userId: "",
                itemType: "",
                itemId: "",
                displayOrder: 0,
                createdAt: Date(),
                itemMetadata: nil,
                title: "",
                artist: "",
                album: "",
                review: "",
                rating: nil,
                user: nil
            )
            ThreadedReplySheet(
                review: dummyReview,
                parentComment: replyComment.comment as Codable,
                currentUserProfile: authViewModel.profile,
                onPost: { _ in
                    Task {
                        await loadReplies()
                    }
                }
            )
        }
        .fullScreenCover(item: $selectedReviewReply) { com in
            CommentDetailView(comment: com, parent: parent, autoFocus: true)
                .environmentObject(authViewModel)
        }
        .fullScreenCover(item: $selectedDiscoveryReply) { com in
            CommentDetailView(comment: com, parent: parent, autoFocus: true)
                .environmentObject(authViewModel)
        }
    }
    
    // MARK: - Comment Components
    private var commentHeader: some View {
        HStack(alignment: .top, spacing: 12) {
            if let author = author, let authorId = authorId {
                NavigationLink(destination: ProfileNavigationHelper.profileView(for: authorId, showCustomNavBar: true)) {
                    HStack(alignment: .top, spacing: 12) {
                        ProfileAvatar(avatarUrl: author.avatar_url, size: 48)
                        
                        VStack(alignment: .leading) {
                            Text(author.displayName ?? "User")
                                .font(.system(size: 17, weight: .semibold))
                            Text("@\(author.username ?? "username")")
                                .appTextStyle(.secondary)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                HStack(alignment: .top, spacing: 12) {
                    ProfileAvatar(avatarUrl: author?.avatar_url, size: 48)
                    
                    VStack(alignment: .leading) {
                        Text(author?.displayName ?? "User")
                            .font(.system(size: 17, weight: .semibold))
                        Text("@\(author?.username ?? "username")")
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                    }
                }
            }
            Spacer()
            Button(action: { showActionSheet = true }) {
                Image(systemName: "ellipsis")
                    .foregroundColor(.secondary)
            }
            .padding(.trailing, 4)
        }
    }

    private var commentBody: some View {
        SimpleMentionText(
            text: content,
            mentionedUsers: mentionedUsers,
            onMentionTapped: { username in
                handleMentionTap(username: username)
            },
            onSongTapped: { songId in
                openSongDetail(songId: songId)
            },
            onAlbumTapped: { _, display in
                openAlbumDetail(display: display)
            },
            onSongDisplayTapped: { display in
                // Fallback only if ID-based load didn’t set linkedSong yet
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    if linkedSong == nil {
                        openSongDetail(display: display)
                    }
                }
            }
        )
        .appTextStyle(.secondary)
        .lineSpacing(4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .simultaneousGesture(TapGesture().onEnded { })
        .fullScreenCover(item: $linkedSong) { song in
            NewSongDetailView(song: song)
        }
        .fullScreenCover(item: $linkedAlbum) { album in
            AlbumDetailView(album: album)
        }
    }
    
    private var mentionedUsers: [Profile] {
        let users: [Profile]
        if let reviewComment = comment as? ReviewComment {
            users = reviewComment.mentionedUsers ?? []
        } else if let discoveryComment = comment as? DiscoveryComment {
            users = discoveryComment.mentionedUsers ?? []
        } else {
            users = []
        }
        
        return users
    }
    
    private func handleMentionTap(username: String) {
        // Strip the @ symbol from the username for lookup
        let cleanUsername = username.hasPrefix("@") ? String(username.dropFirst()) : username
        
        // Find the mentioned user and navigate to their profile
        if let mentionedUser = mentionedUsers.first(where: { $0.username == cleanUsername }) {
            
            // Use DeepLinkService for navigation - this is the correct approach for this app
            if let userId = UUID(uuidString: mentionedUser.id) {
                
                // Use the new navigation method that handles sheet presentation conflicts
                print("[MentionTap] CommentDetailView -> navigating to profile id=\(userId.uuidString) for @\(cleanUsername)")
                DeepLinkService.shared.navigateToProfile(userId: userId)
                
            } else {
                print("[MentionTap][Error] Invalid UUID for mentioned user id=\(mentionedUser.id)")
            }
        } else {
            print("[MentionTap][Error] Mentioned user not found in provided list for @\(cleanUsername)")
        }
    }

    private func openSongDetail(songId: UUID) {
        Task {
            do {
                let song = try await MusicService.shared.fetchSong(id: songId)
                await MainActor.run { self.linkedSong = song }
            } catch {
            }
        }
    }

    private func openSongDetail(display: String) {
        Task {
            do {
                let parts = display.split(separator: "—", maxSplits: 1, omittingEmptySubsequences: true).map { $0.trimmingCharacters(in: .whitespaces) }
                let query: String = parts.count == 2 ? "\(parts[0]) \(parts[1])" : display
                let songs = try await MusicServiceManager.shared.search(query: query)
                if let first = songs.first { await MainActor.run { self.linkedSong = first } }
            } catch {
            }
        }
    }

    private func openAlbumDetail(display: String) {
        Task {
            do {
                let parts = display.split(separator: "—", maxSplits: 1, omittingEmptySubsequences: true).map { $0.trimmingCharacters(in: .whitespaces) }
                let query: String = parts.count == 2 ? "\(parts[0]) \(parts[1])" : display
                let albums = try await MusicServiceManager.shared.searchAlbums(query: query)
                if let first = albums.first { await MainActor.run { self.linkedAlbum = first } }
            } catch {
            }
        }
    }

    private var commentMetadata: some View {
        Text(createdAt.formatted(date: .omitted, time: .shortened) + " · " + createdAt.formatted(date: .long, time: .omitted))
            .appTextStyle(.secondary)
            .foregroundColor(.secondary)
    }

    private var socialActionsBar: some View {
        HStack(spacing: 0) {
            actionButton(systemName: "message", count: commentCount) {
                isInputFocused = true
            }
            Spacer()
                            actionButton(systemName: "arrow.triangle.2.circlepath", count: repostCount, isLiked: isReposted, action: toggleRepost, toggledColor: .blue)
            Spacer()
            actionButton(systemName: "heart", count: likeCount, isLiked: isLiked, action: toggleLike)
            Spacer()
            actionButton(systemName: "square.and.arrow.up", count: 0) {
                showShareSheet = true
            }
        }
        .font(.system(size: 14))
        .foregroundColor(.secondary)
        .padding(.top, 8)
    }

    private func actionButton(systemName: String, count: Int, isLiked: Bool = false, action: @escaping () -> Void, toggledColor: Color = .red) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: getIconName(systemName: systemName, isLiked: isLiked))
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(isLiked ? toggledColor : .secondary)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(isLiked ? toggledColor : .secondary)
                }
            }
            // Increase hit area for easier touch
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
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
        .onHover { isHovered in
            // Optional: Add hover effect for macOS
        }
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

    // MARK: - Replies Section
    private var repliesSection: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            switch parent {
            case .review:
                ForEach(reviewReplies) { reply in
                    TwitterCommentRow(
                        parent: parent,
                        comment: reply,
                        onReply: {
                            commentToReplyInSheet = IdentifiableComment(reply)
                        },
                        onDelete: {
                            Task { await loadReplies() }
                        },
                        navigateToParent: false
                    )
                    .padding(.vertical, 8)
                    // Replies now align flush left (no indentation or guideline)
                    Divider()
                }
            case .discovery:
                ForEach(discoveryReplies) { reply in
                    TwitterCommentRow(
                        parent: parent,
                        comment: reply,
                        onReply: {
                            commentToReplyInSheet = IdentifiableComment(reply)
                        },
                        onDelete: {
                            Task { await loadReplies() }
                        },
                        navigateToParent: false
                    )
                    .padding(.vertical, 8)
                    // Flush left alignment
                    Divider()
                }
            }
        }
    }

    // MARK: - Reply Composer
    private var replyComposerView: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 12) {
                ProfileAvatar.smallTappable(
                    avatarUrl: authViewModel.profile?.avatar_url ?? authViewModel.user?.avatar_url,
                    authorId: AuthService.shared.session?.user.id
                )
                
                MentionTextField(
                    text: $newReply,
                    placeholder: "Post your reply",
                    axis: .vertical,
                    externalFocus: $isInputFocused
                )
                .focused($isInputFocused)
                .lineLimit(1...5)
                
                if !newReply.isEmpty {
                    Button("Post") {
                        // Dismiss keyboard immediately
                        isInputFocused = false
                        Task {
                            await postReply()
                        }
                    }
                    .appTextStyle(.secondary)
                    .foregroundColor(.blue)
                    .transition(.opacity.combined(with: .scale))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(.systemBackground))
        }
    }

    // MARK: - Share Sheet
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
                let url = URL(string: "https://snaremusic.app/comment/\(commentId.uuidString)")!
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
    
    // MARK: - Action Helpers
    private var isCurrentUserComment: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id.uuidString, let authorId = authorId else { return false }
        // Convert both to lowercase strings for case-insensitive comparison
        let currentUserIdLower = currentUserId.lowercased()
        let authorIdLower = authorId.uuidString.lowercased()
        return currentUserIdLower == authorIdLower
    }
    
    // Use a static set to track comments being deleted to prevent duplicates
    private static var deletingComments = Set<UUID>()
    
    private func deleteComment() {
        guard let commentId = commentId else { return }
        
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
                    dismiss() 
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
    
    private func reportComment() {
        showReportSheet = true
    }

    // MARK: - Social helpers
    private func loadSocialData() {
        Task { 
            await loadLikeStatus()
            await loadLikeCount() 
            await loadCommentCount()
            await loadRepostStatus()
            await loadRepostCount()
        }
    }

    private func loadReplies() async {
        guard let commentId = commentId else { return }
        do {
            // Temporary locals to hold replies before assignment
            var fetchedReview: [ReviewComment] = []
            var fetchedDiscovery: [DiscoveryComment] = []
            switch parent {
            case .review:
                if let reviewComment = comment as? ReviewComment {
                    let allComments = try await reviewCommentService.fetchComments(for: reviewComment.reviewId)
                    // Get all replies that have this comment as a parent (direct replies)
                    fetchedReview = allComments.filter { $0.parentId == commentId }
                }
            case .discovery:
                if let discoveryComment = comment as? DiscoveryComment {
                    let allComments = try await discoveryCommentService.fetchComments(for: discoveryComment.discoveryId)
                    // Get all replies that have this comment as a parent (direct replies)
                    fetchedDiscovery = allComments.filter { $0.parentId == commentId }
                }
            }
            await MainActor.run {
                switch parent {
                case .review: reviewReplies = fetchedReview
                case .discovery: discoveryReplies = fetchedDiscovery
                }
            }
        } catch {}
    }
    
    private func loadLikeStatus() async {
        guard let commentId = commentId else { return }
        do {
            async let likedResult = commentLikeService.hasLikedComment(commentId)
            async let countResult = commentLikeService.getLikeCount(for: commentId)
            let (liked, count) = await (try likedResult, try countResult)
            await MainActor.run {
                self.isLiked = liked
                self.likeCount = count
            }
        } catch {}
    }
    
    private func loadLikeCount() async {
        guard let commentId = commentId else { return }
        do {
            let count: Int
            switch parent {
            case .review:
                count = try await reviewCommentService.getLikeCount(for: commentId) ?? 0
            case .discovery:
                count = try await discoveryCommentService.getLikeCount(for: commentId) ?? 0
            }
            await MainActor.run { likeCount = count }
        } catch {}
    }
    
    private func loadCommentCount() async {
        guard let commentId = commentId else { return }
        do {
            let count: Int
            switch parent {
            case .review:
                // Get the review ID from the comment and count replies
                if let reviewComment = comment as? ReviewComment {
                    let allComments = try await reviewCommentService.fetchComments(for: reviewComment.reviewId)
                    count = allComments.filter { $0.parentId == commentId }.count
                } else {
                    count = 0
                }
            case .discovery:
                // Get the discovery ID from the comment and count replies
                if let discoveryComment = comment as? DiscoveryComment {
                    let allComments = try await discoveryCommentService.fetchComments(for: discoveryComment.discoveryId)
                    count = allComments.filter { $0.parentId == commentId }.count
                } else {
                    count = 0
                }
            }
            await MainActor.run { commentCount = count }
        } catch {}
    }

    private func toggleLike() {
        guard let commentId = commentId, !isLoadingLike else { return }
        // Optimistic UI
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

    // MARK: - Composer
    private func postReply() async {
        let content = newReply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty,
              let commentId = commentId,
              let currentUser = authViewModel.profile ?? authViewModel.user,
              let authorUUID = UUID(uuidString: currentUser.id) else { return }

        // Immediately clear input and dismiss keyboard
        let capturedReply = newReply
        await MainActor.run {
            newReply = ""
            isInputFocused = false
        }
        
        let tempId = UUID()

        // Optimistic UI update
        switch parent {
        case .review:
            if let reviewComment = comment as? ReviewComment {
                let placeholder = ReviewComment(
                    id: tempId,
                    reviewId: reviewComment.reviewId,
                    authorId: authorUUID,
                    content: capturedReply,
                    createdAt: Date(),
                    parentId: commentId,
                    author: currentUser,
                    mentionedUsers: []
                )
                await MainActor.run {
                    withAnimation(.easeOut) {
                        reviewReplies.append(placeholder)
                        commentCount += 1
                    }
                }
            }
        case .discovery:
            if let discoveryComment = comment as? DiscoveryComment {
                let placeholder = DiscoveryComment(
                    id: tempId,
                    discoveryId: discoveryComment.discoveryId,
                    authorId: authorUUID,
                    content: capturedReply,
                    createdAt: Date(),
                    parentId: commentId,
                    author: currentUser,
                    mentionedUsers: []
                )
                await MainActor.run {
                    withAnimation(.easeOut) {
                        discoveryReplies.append(placeholder)
                        commentCount += 1
                    }
                }
            }
        }

        do {
            switch parent {
            case .review:
                if let reviewComment = comment as? ReviewComment {
                    let newComment = try await reviewCommentService.addComment(
                        reviewId: reviewComment.reviewId,
                        content: content,
                        parentId: commentId
                    )
                    // Replace placeholder with real data
                    await MainActor.run {
                        if let index = reviewReplies.firstIndex(where: { $0.id == tempId }) {
                            reviewReplies[index] = newComment
                        }
                    }
                }
            case .discovery:
                if let discoveryComment = comment as? DiscoveryComment {
                    let newComment = try await discoveryCommentService.addComment(
                        discoveryId: discoveryComment.discoveryId,
                        content: content,
                        parentId: commentId
                    )
                    // Replace placeholder with real data
                    await MainActor.run {
                        if let index = discoveryReplies.firstIndex(where: { $0.id == tempId }) {
                            discoveryReplies[index] = newComment
                        }
                    }
                }
            }
        } catch {
            // Revert optimistic update on failure
            await MainActor.run {
                withAnimation(.easeOut) {
                    switch parent {
                    case .review:
                        reviewReplies.removeAll { $0.id == tempId }
                    case .discovery:
                        discoveryReplies.removeAll { $0.id == tempId }
                    }
                    commentCount -= 1
                }
            }
        }
    }

    // Add stub for editing comments
    private func editComment() {
                        // Implement edit comment functionality
    }
} 

