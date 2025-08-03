import SwiftUI

/// Detailed view for a Discovery share, mirroring ReviewDetailView styling (likes, comments, share).
struct DiscoveryDetailView: View {
    let discovery: Discovery
    let profile: Profile?
    let targetCommentId: UUID?
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    
    // Social state
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var isLoadingLike = false
    @State private var showShareSheet = false
    @State private var showOptionsSheet = false
    @State private var showLikersSheet = false
    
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
    
    private var song: Song? { discovery.toSong() }
    
    // Check if current user is the creator
    private var isCurrentUserCreator: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id else { 
            print("🐛 [DiscoveryDetailView] No current user ID found")
            return false 
        }
        let discoveryUserIdLower = discovery.userId.lowercased()
        let currentIdLower = currentUserId.uuidString.lowercased()
        let altCurrentIdLower = String(describing: currentUserId).lowercased()
        let isCreator = discoveryUserIdLower == currentIdLower || discoveryUserIdLower == altCurrentIdLower
        
        print("🐛 [DiscoveryDetailView] Ownership check:")
        print("🐛   Discovery user ID: \(discovery.userId)")
        print("🐛   Current user ID: \(currentUserId.uuidString)")
        print("🐛   Is creator: \(isCreator)")
        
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
                let _ = print("🐛 [DiscoveryDetailView] body rendering, likeCount: \(likeCount)")
                VStack(alignment: .leading, spacing: 6) {
                headerRow
                // Discovery pill (matches feed style)
                discoveryPill
                    .padding(.vertical, 2)
                
                // Artwork
                if let song = song {
                    NavigationLink(destination: NewSongDetailView(song: song)) {
                        MusicArtworkView(song: song)
                            .frame(maxWidth: .infinity)
                            .aspectRatio(1, contentMode: .fit)
                            .cornerRadius(12)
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
                print("🔄 [DISCOVERY DETAIL] Pull-to-refresh triggered")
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
                onReport: { /* TODO report */ }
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
        // Comments are now shown inline in the main view
        .onAppear {
            print("🐛 [DiscoveryDetailView] View appeared for discovery: \(discovery.id)")
            
            // Set sheet context flag
            DeepLinkService.shared.isInSheetContext = true
            print("🔗 [DiscoveryDetailView] Set isInSheetContext = true")
            
            Task {
                print("🔄 [DISCOVERY DETAIL] onAppear - fetching fresh comments")
                // Always fetch fresh comments when entering detail view
                await forceRefreshComments()
                await loadSocialData()
                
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
            }
        }
        .onDisappear {
            // Clear sheet context flag
            DeepLinkService.shared.isInSheetContext = false
            print("🔗 [DiscoveryDetailView] Set isInSheetContext = false")
        }
        .onReceive(DeepLinkService.shared.$shouldDismissCurrentSheet) { shouldDismiss in
            if shouldDismiss {
                print("🔗 [DiscoveryDetailView] Received dismiss signal, dismissing sheet")
                DeepLinkService.shared.shouldDismissCurrentSheet = false
                dismiss()
            }
        }
        // Removed refreshReviewData notification listener as it was causing random reviews to appear
    }
    
    private var headerRow: some View {
        HStack(alignment: .top, spacing: 8) {
            if let url = profile?.avatar_url, let userID = UUID(uuidString: profile?.id ?? "") {
                NavigationLink(destination: UserProfileView(userID: userID)) {
                    ProfileAvatar(avatarUrl: url, size: 40)
                }
                .buttonStyle(PlainButtonStyle())
            } else if let url = profile?.avatar_url {
                ProfileAvatar(avatarUrl: url, size: 40)
            }
            VStack(alignment: .leading) {
                Text(profile?.displayName ?? profile?.username ?? "Unknown")
                    .font(.headline)
                Text("@" + (profile?.username ?? ""))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            Spacer()
            // Ellipsis menu for post options
            Button {
                print("🐛 [DiscoveryDetailView] Three-dot menu tapped")
                print("🐛   Is current user creator: \(isCurrentUserCreator)")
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
            print("🐛 [DiscoveryDetailView] Social actions bar rendered - likeCount: \(likeCount), isLiked: \(isLiked)")
        }
        .onChange(of: isLiked) { _, newValue in
            print("🐛 [DiscoveryDetailView] Social actions bar detected isLiked change: \(newValue)")
        }
        .onChange(of: likeCount) { _, newValue in
            print("🐛 [DiscoveryDetailView] Social actions bar detected likeCount change: \(newValue)")
        }
    }
    
    private func actionButton(systemName: String, count: Int, isLiked: Bool = false, action: @escaping () -> Void, toggledColor: Color = .red, isLoading: Bool = false) -> some View {
        HStack(spacing: 6) {
            if isLoading {
                ProgressView()
                    .scaleEffect(0.6)
                    .transition(.opacity)
            } else {
                Image(systemName: getIconName(systemName: systemName, isLiked: isLiked))
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(isLiked ? toggledColor : .secondary)
                    .scaleEffect(isLiked ? 1.1 : 1.0)
                    .animation(.easeInOut(duration: 0.15), value: isLiked)
            }
            if count > 0 && !isLoading {
                Text("\(count)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(isLiked ? toggledColor : .secondary)
                    .animation(.easeInOut(duration: 0.15), value: isLiked)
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
        .animation(.easeInOut(duration: 0.1), value: isLoading)
        .onTapGesture {
            print("🐛 [DiscoveryDetailView] \(systemName) button tap gesture detected!")
            if !isLoading {
                print("🐛 [DiscoveryDetailView] \(systemName) button action executing...")
                
                // Add haptic feedback for like button
                if systemName == "heart" {
                    let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                    impactFeedback.impactOccurred()
                }
                
                action()
            } else {
                print("🐛 [DiscoveryDetailView] \(systemName) button blocked - loading")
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
        guard !isLoadingLike else { 
            print("🐛 [DiscoveryDetailView] toggleLike blocked - already loading")
            return 
        }
        print("🐛 [DiscoveryDetailView] toggleLike called for discovery: \(discovery.id)")
        print("🐛 [DiscoveryDetailView] Current like state: \(isLiked)")
        print("🐛 [DiscoveryDetailView] Current like count: \(likeCount)")
        
        isLoadingLike = true
        let wasLiked = isLiked
        
        // Optimistic update with immediate animation
        withAnimation(.easeInOut(duration: 0.2)) {
            isLiked.toggle()
            likeCount += isLiked ? 1 : -1
        }
        
        print("🐛 [DiscoveryDetailView] Optimistic update - isLiked: \(isLiked), likeCount: \(likeCount)")
        
        Task {
            do {
                print("🐛 [DiscoveryDetailView] Starting backend operation...")
                if wasLiked {
                    print("🐛 [DiscoveryDetailView] Unliking discovery...")
                    try await discoveryService.unlikeDiscovery(discovery.id.uuidString)
                    print("🐛 [DiscoveryDetailView] Discovery unliked successfully")
                } else {
                    print("🐛 [DiscoveryDetailView] Liking discovery...")
                    try await discoveryService.likeDiscovery(discovery.id.uuidString)
                    print("🐛 [DiscoveryDetailView] Discovery liked successfully")
                }
                
                // Refresh the actual state from the database
                await loadLikeStatus()
                await loadLikeCount()
                
                await MainActor.run { 
                    isLoadingLike = false
                    print("🐛 [DiscoveryDetailView] Loading completed, isLoadingLike: false")
                }
            } catch {
                print("🐛 [DiscoveryDetailView] ❌ Error toggling like: \(error)")
                print("🐛 [DiscoveryDetailView] ❌ Error type: \(type(of: error))")
                print("🐛 [DiscoveryDetailView] ❌ Error description: \(String(describing: error))")
                
                // If it's a database error, show a helpful message
                if let error = error as? NSError {
                    if error.localizedDescription.contains("relation") || error.localizedDescription.contains("does not exist") {
                        print("🐛 [DiscoveryDetailView] ❌ Database table issue detected - discovery_likes table may not exist")
                    }
                }
                
                await MainActor.run {
                    // Revert optimistic update with animation
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isLiked = wasLiked
                        likeCount += wasLiked ? 1 : -1
                    }
                    isLoadingLike = false
                    print("🐛 [DiscoveryDetailView] Reverted optimistic update due to error")
                }
            }
        }
    }
    
    private func deleteDiscovery() {
        print("🐛 [DiscoveryDetailView] deleteDiscovery called for discovery: \(discovery.id)")
        
        // Immediately notify for UI updates
        NotificationCenter.default.post(name: .discoveryDeleted, object: discovery.id)
        print("🐛 [DiscoveryDetailView] Posted discoveryDeleted notification")
        
        Task {
            do {
                print("🐛 [DiscoveryDetailView] Starting backend deletion")
                try await DiscoveryService.shared.deleteDiscovery(discoveryId: discovery.id)
                print("🐛 [DiscoveryDetailView] Backend deletion successful")
                await MainActor.run {
                    print("🐛 [DiscoveryDetailView] Dismissing view")
                    dismiss()
                }
            } catch {
                print("🐛 [DiscoveryDetailView] Error deleting discovery: \(error)")
                // If deletion fails, we should probably show an error or refresh
                await MainActor.run {
                    print("🐛 [DiscoveryDetailView] Dismissing view after error")
                    dismiss()
                }
            }
        }
    }

    private func loadSocialData() async {
        print("🐛 [DiscoveryDetailView] Loading social data for discovery: \(discovery.id)")
        await loadLikeStatus()
        await loadLikeCount()
        await loadCommentCount()
        await loadRepostStatus()
        await loadRepostCount()
        print("🐛 [DiscoveryDetailView] Social data loading completed")
    }

    private func loadLikeStatus() async {
        do {
            print("🐛 [DiscoveryDetailView] Loading like status...")
            let liked = try await discoveryService.hasLikedDiscovery(discovery.id.uuidString)
            await MainActor.run { 
                isLiked = liked
                print("🐛 [DiscoveryDetailView] Like status loaded: \(liked)")
            }
        } catch {
            print("🐛 [DiscoveryDetailView] Error loading like status: \(error)")
        }
    }
    
    private func loadLikeCount() async {
        do {
            print("🐛 [DiscoveryDetailView] Loading like count...")
            let count = try await discoveryService.getLikeCount(for: discovery.id.uuidString)
            await MainActor.run { 
                likeCount = count
                print("🐛 [DiscoveryDetailView] Like count loaded: \(count)")
            }
        } catch {
            print("🐛 [DiscoveryDetailView] Error loading like count: \(error)")
        }
    }

    private func loadCommentCount() async {
        do {
            let count = try await discoveryCommentService.getCommentCount(for: discovery.id.uuidString)
            await MainActor.run { commentCount = count }
        } catch {
            print("Error loading comment count: \(error)")
            await MainActor.run { commentCount = 0 }
        }
    }
    
    private func loadRepostStatus() async {
        do {
            let reposted = try await RepostService.shared.hasReposted(contentType: .discovery, contentId: discovery.id)
            await MainActor.run { isReposted = reposted }
        } catch {
            print("❌ Error loading repost status: \(error.localizedDescription)")
        }
    }
    
    private func loadRepostCount() async {
        do {
            let count = try await RepostService.shared.getRepostCount(contentType: .discovery, contentId: discovery.id)
            await MainActor.run { repostCount = count }
        } catch {
            print("❌ Error loading repost count: \(error.localizedDescription)")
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
            HStack(spacing: 12) {
                if let currentUser = authViewModel.profile, let currentUserId = AuthService.shared.session?.user.id {
                    NavigationLink(destination: UserProfileView(userID: currentUserId)) {
                        ProfileAvatar(avatarUrl: currentUser.avatar_url, size: 32)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else if let currentUser = authViewModel.profile {
                    ProfileAvatar(avatarUrl: currentUser.avatar_url, size: 32)
                }
                MentionTextField(
                    text: $newComment,
                    placeholder: "Post your reply...",
                    axis: .vertical
                )
                .focused($isInputFocused)
                .lineLimit(1...4)
                Button("Post") {
                    Task { await postComment() }
                }
                .disabled(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .foregroundColor(.blue)
                .appTextStyle(.body)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(.systemBackground))
        }
    }
    
    // MARK: - Load & Post Comments
    private func loadComments() async {
        print("🔍 [DISCOVERY DEBUG] loadComments called for discovery: \(discovery.id.uuidString)")
        do {
            let rawComments = try await discoveryCommentService.fetchComments(for: discovery.id.uuidString)
            print("🔍 [DISCOVERY DEBUG] Fetched \(rawComments.count) raw comments")
            
            for (index, comment) in rawComments.enumerated() {
                print("🔍 [DISCOVERY DEBUG] Comment \(index): id=\(comment.id), mentionedUsers=\(comment.mentionedUsers?.count ?? 0)")
                if let mentionedUsers = comment.mentionedUsers {
                    for user in mentionedUsers {
                        print("🔍 [DISCOVERY DEBUG]   - Mentioned user: \(user.username ?? "nil") (\(user.id))")
                    }
                }
            }
            
            let roots = rawComments.filter { $0.parentId == nil }
            print("🔍 [DISCOVERY DEBUG] Filtered to \(roots.count) root comments")
            await MainActor.run { comments = roots }
        } catch {
            print("❌ [DISCOVERY DEBUG] Error loading comments: \(error)")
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
            print("Error force refreshing comments: \(error)")
        }
    }
    private func postComment() async {
        let content = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        
        // Optimistically clear input and dismiss keyboard immediately
        await MainActor.run {
            newComment = ""
            replyTarget = nil
            isInputFocused = false
        }
        
        do {
            let newCommentObj = try await discoveryCommentService.addComment(discoveryId: discovery.id.uuidString, content: content, parentId: replyTarget?.id)
            
            // Add a small delay to ensure mentions are processed in the database
            try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
            
            // Force refresh to get the complete data including mentions
            await forceRefreshComments()
            
            await MainActor.run {
                commentCount += 1
            }
        } catch {
            print("Error posting comment: \(error)")
        }
    }
}

#if DEBUG
struct DiscoveryDetailView_Previews: PreviewProvider {
    static var previews: some View {
        let dummy = Discovery(
            id: UUID(),
            userId: UUID().uuidString,
            itemType: "song",
            itemId: UUID().uuidString,
            title: "Sample Song",
            artist: "Artist",
            album: "Album",
            message: "You have to check this out!",
            metadata: nil,
            createdAt: Date(),
            user: nil
        )
        DiscoveryDetailView(discovery: dummy, profile: nil, targetCommentId: nil)
    }
}
#endif 