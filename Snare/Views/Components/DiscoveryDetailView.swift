import SwiftUI

/// Detailed view for a Discovery share, mirroring ReviewDetailView styling (likes, comments, share).
struct DiscoveryDetailView: View {
    let discovery: Discovery
    let profile: Profile?
    let targetCommentId: UUID?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.heroNamespace) private var heroNamespace
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedProfileForNavigation: UUID? = nil
    
    // Social state
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var isLoadingLike = false
    @State private var showShareSheet = false
    @State private var showOptionsSheet = false
    @State private var showLikersSheet = false
    @State private var showReportSheet = false
    
    // Repost state
    @State private var isReposted = false
    @State private var repostCount = 0
    @State private var isLoadingRepost = false
    
    // Comments
    @State private var comments: [DiscoveryComment] = []
    @State private var newComment: String = ""
    @State private var replyTarget: DiscoveryComment? = nil
    @FocusState private var isInputFocused: Bool


    @StateObject private var discoveryService = DiscoveryService.shared
    @StateObject private var discoveryCommentService = DiscoveryCommentService.shared
    @StateObject private var socialStateManager = SocialStateManager.shared
    
    private var song: Song? { discovery.toSong() }
    
    // Check if current user is the creator
    private var isCurrentUserCreator: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id else { 
            return false 
        }
        let discoveryUserIdLower = discovery.userId.lowercased()
        let currentIdLower = currentUserId.uuidString.lowercased()
        let altCurrentIdLower = String(describing: currentUserId).lowercased()
        let isCreator = discoveryUserIdLower == currentIdLower || discoveryUserIdLower == altCurrentIdLower
        
        
        return isCreator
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
            
        ScrollViewReader { scrollProxy in
            ScrollView {

                VStack(alignment: .leading, spacing: 6) {
                headerRow
                // Discovery pill (matches feed style)
                discoveryPill
                    .padding(.vertical, 2)
                
                // Artwork
                if let song = song {
                    NavigationLink(destination: NewSongDetailView(song: song)) {
                        if let ns = heroNamespace {
                            ArtworkView(item: .song(song))
                                .frame(maxWidth: .infinity)
                                .aspectRatio(1, contentMode: .fit)
                                .cornerRadius(12)
                                .matchedGeometryEffect(id: "artwork-discovery-\(discovery.id)", in: ns)
                        } else {
                            ArtworkView(item: .song(song))
                                .frame(maxWidth: .infinity)
                                .aspectRatio(1, contentMode: .fit)
                                .cornerRadius(12)
                        }
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                
                // Album title and artist (clearly distinguished from comments)
                VStack(alignment: .leading, spacing: 4) {
                    Text(discovery.title ?? "Unknown")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.primary)
                    
                    if let artist = discovery.artist, !artist.isEmpty {
                        Text(artist)
                            .appTextStyle(.body)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 4)
                
                // User's message/comment (if any)
                if let message = discovery.message, !message.isEmpty {
                    Text(message)
                        .font(.body)
                        .foregroundColor(.primary)
                        .padding(.vertical, 4)
                }
                
                // Timestamp
                Text(discovery.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.footnote)
                    .foregroundColor(.secondary)
                
                // Social bar - consistent order: Comment, Repost, Like, Share
                socialActionsBar
                
                // View Likers
                if likeCount > 0 {
                    Button(action: { showLikersSheet = true }) {
                        Text("Liked by **\(likeCount)** \(likeCount == 1 ? "person" : "people")")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 4)
                }
                
                Divider().padding(.vertical, 4)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(comments) { comment in
                        TwitterCommentRow(
                            parent: .discovery(id: discovery.id.uuidString),
                            comment: comment,
                            onReply: {
                                replyTarget = comment
                            },
                            onDelete: {
                                // Immediately remove comment from UI for instant feedback
                                if let index = comments.firstIndex(where: { $0.id == comment.id }) {
                                    comments.remove(at: index)
                                    commentCount = max(0, commentCount - 1)
                                    // Update social state manager
                                    socialStateManager.updateDiscoveryCommentCount(for: discovery.id.uuidString, commentCount: commentCount)
                                }
                                // Force refresh from server to ensure consistency
                                Task { await forceRefreshComments() }
                            },
                            isHighlighted: targetCommentId == comment.id,
                            mentionedUsers: comment.mentionedUsers ?? []
                        )
                        .id(comment.id)
                        .padding(.vertical, 8)
                        Divider()
                    }
                }
            }
            .padding()
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ScrollToComment"))) { notification in
                if let commentId = notification.object as? UUID {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        withAnimation {
                            scrollProxy.scrollTo(commentId, anchor: .center)
                        }
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("DiscoveryCommentAdded"))) { _ in
                Task {
                    await forceRefreshComments()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("DiscoveryCommentDeleted"))) { _ in
                Task {
                    await forceRefreshComments()
                }
            }
            .refreshable {
                await forceRefreshComments()
            }
        }
        }
        .background(Color(.systemBackground))
        .safeAreaInset(edge: .bottom) {
            replyComposerView
        }
        }
        .navigationBarHidden(true)
        .navigationBarBackButtonHidden(true)
        .swipeToGoBack()
        .sheet(isPresented: $showOptionsSheet) {
            DiscoveryOptionsSheet(
                isCurrentUserCreator: isCurrentUserCreator,
                onDelete: { deleteDiscovery() },
                onReport: { showReportSheet = true }
            )
        }
        .sheet(isPresented: $showLikersSheet) {
            DiscoveryLikersSheet(discoveryId: discovery.id)
        }
        .sheet(isPresented: $showShareSheet) {
            DiscoveryShareSheet(
                discovery: discovery,
                onDismiss: {
                    showShareSheet = false
                }
            )
        }
        .sheet(isPresented: $showReportSheet) {
            ReportSheet(
                contentType: .discovery(id: discovery.id),
                onDismiss: {
                    showReportSheet = false
                }
            )
        }
        // Comments are now shown inline in the main view
        .onAppear {
            
            // Set sheet context flag
            DeepLinkService.shared.isInSheetContext = true
            
            Task {
                // Always fetch fresh comments when entering detail view
                async let commentsTask = forceRefreshComments()
                async let socialTask = loadSocialData()
                await commentsTask
                await socialTask
                
                // Handle target comment ID for inline scrolling
                if targetCommentId != nil {
                    // Add a small delay to ensure the view is stable and comments are loaded
                    try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                    await MainActor.run {
                        // Scroll to the target comment in the inline view
                        NotificationCenter.default.post(name: NSNotification.Name("ScrollToComment"), object: targetCommentId)
                        // Remove highlight after 2 seconds
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            // The highlighting will be handled by the isHighlighted parameter
                        }
                    }
                }
                
                // Update social state manager with current state
                await MainActor.run {
                    socialStateManager.updateDiscoveryState(
                        for: discovery.id.uuidString,
                        state: SocialStateManager.SocialState(
                            isLiked: isLiked,
                            likeCount: likeCount,
                            isReposted: isReposted,
                            repostCount: repostCount,
                            commentCount: commentCount
                        )
                    )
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
        .fullScreenCover(item: $selectedProfileForNavigation) { profileId in
            UserProfileView(userID: profileId, showCustomNavBar: true)
        }
        // Removed refreshReviewData notification listener as it was causing random reviews to appear
    }
    
    private var headerRow: some View {
        HStack(alignment: .top, spacing: 8) {
            if let url = profile?.avatar_url, let userID = UUID(uuidString: profile?.id ?? "") {
                Button(action: {
                    selectedProfileForNavigation = userID
                }) {
                    ProfileAvatar(avatarUrl: url, size: 40)
                }
                .buttonStyle(PlainButtonStyle())
            } else if let url = profile?.avatar_url {
                ProfileAvatar(avatarUrl: url, size: 40)
            }
            VStack(alignment: .leading) {
                if let userID = UUID(uuidString: profile?.id ?? "") {
                    Button(action: {
                        selectedProfileForNavigation = userID
                    }) {
                        VStack(alignment: .leading) {
                            Text(profile?.displayName ?? profile?.username ?? "Unknown")
                                .font(.headline)
                                .foregroundColor(.primary)
                            Text("@" + (profile?.username ?? ""))
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    VStack(alignment: .leading) {
                        Text(profile?.displayName ?? profile?.username ?? "Unknown")
                            .font(.headline)
                        Text("@" + (profile?.username ?? ""))
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }
            }
            Spacer()
            // Ellipsis menu for post options
            Button {
                showOptionsSheet = true
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 20))
                    .foregroundColor(.primary)
            }
        }
    }
    
    // MARK: - Social Actions Bar (consistent with ReviewDetailView)
    private var socialActionsBar: some View {
        HStack(spacing: 0) {
            actionButton(systemName: "message", count: commentCount) {
                // Clear any existing reply target when tapping the comment button
                replyTarget = nil
                isInputFocused = true
            }
            Spacer()
                            actionButton(systemName: "arrow.triangle.2.circlepath", count: repostCount, isLiked: isReposted, action: toggleRepost, toggledColor: .blue, isLoading: isLoadingRepost)
            Spacer()
            actionButton(systemName: "heart", count: likeCount, isLiked: isLiked, action: toggleLike, isLoading: isLoadingLike)
                .id("likeButton-\(isLiked)-\(likeCount)")  // Force refresh on state change
            Spacer()
            actionButton(systemName: "square.and.arrow.up", count: 0) {
                showShareSheet = true
            }
        }
        .font(.system(size: 14))
        .foregroundColor(.secondary)
        .padding(.top, 8)
        .onAppear {
        }
        .onChange(of: isLiked) { _, newValue in
        }
        .onChange(of: likeCount) { _, newValue in
        }
    }
    
    private func actionButton(systemName: String, count: Int, isLiked: Bool = false, action: @escaping () -> Void, toggledColor: Color = .red, isLoading: Bool = false) -> some View {
        HStack(spacing: 6) {
            if isLoading {
                ProgressView()
                    .scaleEffect(0.6)
                    .transition(.snareFade)
            } else {
                Image(systemName: getIconName(systemName: systemName, isLiked: isLiked))
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(isLiked ? toggledColor : .secondary)
                    .scaleEffect(isLiked ? 1.1 : 1.0)
                    .animation(.snareLikeToggle, value: isLiked)
            }
            if count > 0 && !isLoading {
                Text("\(count)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(isLiked ? toggledColor : .secondary)
                    .animation(.snareLikeToggle, value: isLiked)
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
        .scaleEffect(isLoading ? 0.95 : 1.0)
        .animation(.snareMicroInteraction, value: isLoading)
        .onTapGesture {
            if !isLoading {
                
                // Add haptic feedback for like button
                if systemName == "heart" {
                    let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                    impactFeedback.impactOccurred()
                }
                
                action()
            } else {
            }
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
    
    private func toggleRepost() {
        guard !isLoadingRepost else { return }
        isLoadingRepost = true
        
        let wasReposted = isReposted
        
        // Optimistic UI update
        isReposted.toggle()
        repostCount += isReposted ? 1 : -1
        
        Task {
            do {
                if wasReposted {
                    try await RepostService.shared.deleteRepost(contentType: .discovery, contentId: discovery.id)
                } else {
                    try await RepostService.shared.createRepost(contentType: .discovery, contentId: discovery.id)
                }
                
                // Refresh data after operation
                await loadRepostStatus()
                await loadRepostCount()
                
                await MainActor.run { 
                    isLoadingRepost = false
                    // Update social state manager
                    socialStateManager.updateDiscoveryRepostState(
                        for: discovery.id.uuidString,
                        isReposted: isReposted,
                        repostCount: repostCount
                    )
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
    
    private func toggleLike() {
        guard !isLoadingLike else { 
            return 
        }
        
        isLoadingLike = true
        let wasLiked = isLiked
        
        // Optimistic update with immediate animation
        withAnimation(.snareStateChange) {
            isLiked.toggle()
            likeCount += isLiked ? 1 : -1
        }
        
        
        Task {
            do {
                if wasLiked {
                    try await discoveryService.unlikeDiscovery(discovery.id.uuidString)
                } else {
                    try await discoveryService.likeDiscovery(discovery.id.uuidString)
                }
                
                // Refresh the actual state from the database
                await loadLikeStatus()
                await loadLikeCount()
                
                await MainActor.run { 
                    isLoadingLike = false
                    // Update social state manager
                    socialStateManager.updateDiscoveryLikeState(
                        for: discovery.id.uuidString,
                        isLiked: isLiked,
                        likeCount: likeCount
                    )
                }
            } catch {
                
                // If it's a database error, show a helpful message
                if let error = error as? NSError {
                    if error.localizedDescription.contains("relation") || error.localizedDescription.contains("does not exist") {
                    }
                }
                
                await MainActor.run {
                    // Revert optimistic update with animation
                    withAnimation(.snareStateChange) {
                        isLiked = wasLiked
                        likeCount += wasLiked ? 1 : -1
                    }
                    isLoadingLike = false
                }
            }
        }
    }
    
    private func deleteDiscovery() {
        
        // Immediately notify for UI updates (normalize to String)
        NotificationCenter.default.post(name: .discoveryDeleted, object: discovery.id.uuidString)
        
        Task {
            do {
                try await DiscoveryService.shared.deleteDiscovery(discoveryId: discovery.id)
                await MainActor.run {
                    dismiss()
                }
            } catch {
                // If deletion fails, we should probably show an error or refresh
                await MainActor.run {
                    dismiss()
                }
            }
        }
    }

    private func loadSocialData() async {
        await loadLikeStatus()
        await loadLikeCount()
        await loadCommentCount()
        await loadRepostStatus()
        await loadRepostCount()
    }

    private func loadLikeStatus() async {
        do {
            let liked = try await discoveryService.hasLikedDiscovery(discovery.id.uuidString)
            await MainActor.run { 
                isLiked = liked
            }
        } catch {
        }
    }
    
    private func loadLikeCount() async {
        do {
            let count = try await discoveryService.getLikeCount(for: discovery.id.uuidString)
            await MainActor.run { 
                likeCount = count
            }
        } catch {
        }
    }

    private func loadCommentCount() async {
        do {
            let count = try await discoveryCommentService.getCommentCount(for: discovery.id.uuidString)
            await MainActor.run { 
                commentCount = count
                // Update social state manager
                socialStateManager.updateDiscoveryCommentCount(for: discovery.id.uuidString, commentCount: count)
            }
        } catch {
            await MainActor.run { 
                commentCount = 0
                // Update social state manager
                socialStateManager.updateDiscoveryCommentCount(for: discovery.id.uuidString, commentCount: 0)
            }
        }
    }
    
    private func loadRepostStatus() async {
        do {
            let reposted = try await RepostService.shared.hasReposted(contentType: .discovery, contentId: discovery.id)
            await MainActor.run { isReposted = reposted }
        } catch {
        }
    }
    
    private func loadRepostCount() async {
        do {
            let count = try await RepostService.shared.getRepostCount(contentType: .discovery, contentId: discovery.id)
            await MainActor.run { repostCount = count }
        } catch {
        }
    }

    // MARK: - Discovery Pill (re-used style)
    private var discoveryPill: some View {
        Text("DISCOVERY")
            .font(.caption2.bold())
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                LinearGradient(colors: [Color.purple, Color.indigo], startPoint: .top, endPoint: .bottom)
            )
            .clipShape(Capsule())
    }
    
    // MARK: - Reply Composer
    private var replyComposerView: some View {
        VStack(spacing: 0) {
            Divider()
            
            // Reply target indicator
            if let replyTarget = replyTarget {
                HStack {
                    Text("Replying to @\(replyTarget.author?.username ?? replyTarget.author?.displayName ?? "user")")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("Cancel") {
                        self.replyTarget = nil
                        self.newComment = ""
                    }
                    .font(.caption)
                    .foregroundColor(.blue)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 12)
            }
            
            HStack(spacing: 12) {
                ProfileAvatar.smallTappable(
                    avatarUrl: authViewModel.user?.avatar_url,
                    authorId: AuthService.shared.session?.user.id
                )
                
                MentionTextField(
                    text: $newComment,
                    placeholder: replyTarget == nil ? "Add a comment..." : "Post your reply...",
                    axis: .vertical,
                    externalFocus: $isInputFocused
                )
                .focused($isInputFocused)
                
                if !newComment.isEmpty {
                    Button(action: {
                        Task { await postComment() }
                    }) {
                        Text("Post")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Color.blue)
                            .clipShape(Capsule())
                    }
                    .transition(.snareBadge)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(.systemBackground))
        }
    }
    
    // MARK: - Load & Post Comments
    private func loadComments() async {
        do {
            let rawComments = try await discoveryCommentService.fetchComments(for: discovery.id.uuidString)
            
            for (index, comment) in rawComments.enumerated() {
                if let mentionedUsers = comment.mentionedUsers {
                    for user in mentionedUsers {
                    }
                }
            }
            
            let roots = rawComments.filter { $0.parentId == nil }
            await MainActor.run { comments = roots }
        } catch {
        }
    }
    
    /// Force refresh comments by clearing cache and fetching fresh data
    private func forceRefreshComments() async {
        do {
            discoveryCommentService.clearCache(for: discovery.id.uuidString)
            let rawComments = try await discoveryCommentService.fetchComments(for: discovery.id.uuidString)
            let roots = rawComments.filter { $0.parentId == nil }
            await MainActor.run { comments = roots }
        } catch {
        }
    }
    private func postComment() async {
        let content = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        // DiscoveryDetailView: postComment

        // Build optimistic placeholder
        let tempId = UUID()
        let currentUserId = AuthService.shared.session?.user.id ?? UUID()
        let placeholder = DiscoveryComment(
            id: tempId,
            discoveryId: discovery.id.uuidString,
            authorId: currentUserId,
            content: content,
            createdAt: Date(),
            parentId: replyTarget?.id,
            author: authViewModel.user,
            mentionedUsers: nil
        )
        await MainActor.run {
            withAnimation(.easeOut) {
                comments.append(placeholder)
            }
            commentCount += 1
            newComment = ""
            isInputFocused = false
            replyTarget = nil
        }
        // Scroll to optimistic comment
        NotificationCenter.default.post(name: NSNotification.Name("ScrollToComment"), object: tempId)

        do {
            // DiscoveryDetailView: sending comment to server
            let newCommentObj = try await discoveryCommentService.addComment(discoveryId: discovery.id.uuidString, content: content, parentId: placeholder.parentId)
            // DiscoveryDetailView: comment posted
            await MainActor.run {
                if let idx = comments.firstIndex(where: { $0.id == tempId }) {
                    comments[idx] = newCommentObj
                }
            }
        } catch {
            // DiscoveryDetailView: failed to post comment
            await MainActor.run {
                if let idx = comments.firstIndex(where: { $0.id == tempId }) {
                    comments.remove(at: idx)
                    commentCount = max(0, commentCount - 1)
                }
            }
        }
    }
}

 