import SwiftUI

/// Compact card for Discovery shares in the feed – small artwork on the left, details on the right.
struct FeedDiscoveryCompactCard: View {
    let discovery: Discovery
    let profile: Profile?
    var showShadow: Bool = true // NEW
    var showBackground: Bool = true // NEW

    // Callbacks matching the larger card so HomeView can swap easily.
    var onUserTapped: (() -> Void)? = nil
    var onCardTapped: (() -> Void)? = nil
    var onAlbumArtTapped: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    var onReport: (() -> Void)? = nil
    var reposter: Profile? = nil

    @Environment(\.colorScheme) private var colorScheme

    // MARK: - Derived helpers
    private var song: Song? { discovery.toSong() }
    private var username: String { profile?.displayName ?? profile?.username ?? "Unknown" }
    private var avatarUrl: String? { profile?.avatar_url }
    private var title: String { song?.title ?? discovery.title ?? "Unknown" }
    private var artist: String { song?.artist ?? discovery.artist ?? "" }

    // Social state (simplified copy from big card)
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var isLoadingLike = false

    @State private var isReposted = false
    @State private var repostCount = 0
    @State private var isLoadingRepost = false

    @State private var showOptionsSheet = false
    @State private var showReportSheet = false
    @State private var showLikersSheet = false
    @State private var showShareSheet = false

    @StateObject private var discoveryService = DiscoveryService.shared
    @StateObject private var discoveryCommentService = DiscoveryCommentService.shared
    @StateObject private var socialStateManager = SocialStateManager.shared

    private var isCurrentUserCreator: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id else { return false }
        return discovery.userId.lowercased() == currentUserId.uuidString.lowercased()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let reposter = reposter {
                RepostHeader(reposter: reposter)
                    .padding(.bottom, 4) // Keep some space between header and card content
            }
            
            VStack(alignment: .leading, spacing: 0) {
                header
                contentRow
            }
            
        }
        .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .background(showBackground ? cardBackground : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: showBackground ? 16 : 0, style: .continuous))
        .shadow(color: showShadow ? shadowColor : .clear, radius: showShadow ? 4 : 0, x: 0, y: 2)
        .onTapGesture { 
            // Prefetch discovery comments to speed up detail view
            Task.detached {
                try? await DiscoveryCommentService.shared.prefetchComments(for: discovery.id.uuidString)
            }
            onCardTapped?() 
        }
        .onAppear {
            Task { await loadSocialData() }
        }
        .onReceive(socialStateManager.discoveryStatePublisher(for: discovery.id.uuidString)) { state in
            // Update local state from social state manager
            isLiked = state.isLiked
            likeCount = state.likeCount
            isReposted = state.isReposted
            repostCount = state.repostCount
            commentCount = state.commentCount
        }
        .contextMenu {
            if isCurrentUserCreator {
                Button(role: .destructive) { onDelete?() } label: { Label("Delete", systemImage: "trash") }
            } else {
                Button { showReportSheet = true } label: { Label("Report", systemImage: "exclamationmark.bubble") }
            }
        }
        .sheet(isPresented: $showShareSheet) {
            DiscoveryShareSheet(
                discovery: discovery,
                onDismiss: {
                    showShareSheet = false
                }
            )
        }
    }

    // MARK: - Sub views
    private var header: some View {
        HStack(spacing: 6) {
            if let userID = UUID(uuidString: profile?.id ?? "") {
                if let onUserTapped = onUserTapped {
                    // Use callback when provided (for fullScreenCover contexts)
                    Button(action: onUserTapped) {
                        ProfileAvatar(
                            avatarUrl: profile?.avatar_url, 
                            size: 24
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    // Use NavigationLink when no callback provided (for normal navigation contexts)
                    NavigationLink(destination: ProfileNavigationHelper.profileView(for: userID)) {
                        ProfileAvatar(
                            avatarUrl: profile?.avatar_url, 
                            size: 24
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            } else {
                // Show avatar placeholder even without valid user ID
                ProfileAvatar(
                    avatarUrl: profile?.avatar_url, 
                    size: 24
                )
            }
            
            if let name = profile?.displayName ?? profile?.username {
                if let userID = UUID(uuidString: profile?.id ?? "") {
                    if let onUserTapped = onUserTapped {
                        // Use callback when provided (for fullScreenCover contexts)
                        Button(action: onUserTapped) {
                            Text(name)
                                .appTextStyle(.secondary)
                                .lineLimit(1)
                        }
                        .buttonStyle(PlainButtonStyle())
                    } else {
                        // Use NavigationLink when no callback provided (for normal navigation contexts)
                        NavigationLink(destination: ProfileNavigationHelper.profileView(for: userID)) {
                            Text(name)
                                .appTextStyle(.secondary)
                                .lineLimit(1)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                } else {
                    Text(name)
                        .appTextStyle(.secondary)
                        .lineLimit(1)
                }
            } else {
                Text(headerText)
                    .appTextStyle(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            Text(discovery.createdAt.smartTimeAgoDisplay())
                .font(.system(size: 12))
                .foregroundColor(.secondary)
        }
    }

    private var headerText: String {
        isCurrentUserCreator ? "You shared a recommendation" : "\(username) shared a recommendation"
    }

    private var contentRow: some View {
        HStack(alignment: .center, spacing: 12) {
            if let song = song {
                Button { onAlbumArtTapped?() } label: {
                    ArtworkView(item: .song(song))
                        .frame(width: 60, height: 60)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(PlainButtonStyle())
            }

            VStack(alignment: .leading, spacing: 4) {
                // Textual details
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    if !artist.isEmpty {
                        Text(artist)
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    if let message = discovery.message, !message.isEmpty {
                        Text(message)
                            .appTextStyle(.secondary)
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                    }
                }

                // Social buttons positioned under the text, aligned with this column
                socialBar
            }
            Spacer()
        }
        .padding(.top, 8)
    }

    // Removed discovery pill per design change

    private var socialBar: some View {
        HStack {
            Button(action: { onCardTapped?() }) {
                Image(systemName: "message")
                if commentCount > 0 { Text("\(commentCount)") }
            }
            .buttonStyle(PlainButtonStyle())

            Spacer(minLength: 16)

            Button(action: { toggleRepost() }) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .foregroundColor(isReposted ? .blue : .secondary)
                if repostCount > 0 { Text("\(repostCount)") }
            }
            .buttonStyle(PlainButtonStyle())
            .disabled(isLoadingRepost)

            Spacer(minLength: 16)

            HStack(spacing: 8) {
                // Like / Unlike button
                Button(action: toggleLike) {
                    Image(systemName: isLiked ? "heart.fill" : "heart")
                        .foregroundColor(isLiked ? .red : .secondary)
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(isLoadingLike)

                // Show likers sheet when tapping the count
                if likeCount > 0 {
                    Button(action: { showLikersSheet = true }) {
                        Text("\(likeCount)")
                    }
                    .buttonStyle(PlainButtonStyle())
                    .sheet(isPresented: $showLikersSheet) {
                        DiscoveryLikersSheet(discoveryId: discovery.id)
                    }
                }
            }

            Spacer(minLength: 16)

            Button(action: { showShareSheet = true }) {
                Image(systemName: "square.and.arrow.up")
            }
            .buttonStyle(PlainButtonStyle())
        }
        .font(.system(size: 14, weight: .medium))
        .foregroundColor(.secondary)
        .padding(.top, 6)
    }

    // MARK: - Social actions (stubs similar to big card – they call same service)
    private func toggleLike() {
        guard !isLoadingLike else { return }
        isLoadingLike = true

        let wasLiked = isLiked
        // Optimistic UI update
        isLiked.toggle()
        likeCount += isLiked ? 1 : -1
        
        // Update social state manager immediately for optimistic UI
        socialStateManager.updateDiscoveryLikeState(
            for: discovery.id.uuidString,
            isLiked: isLiked,
            likeCount: likeCount
        )

        Task {
            do {
                if wasLiked {
                    try await discoveryService.unlikeDiscovery(discovery.id.uuidString)
                } else {
                    try await discoveryService.likeDiscovery(discovery.id.uuidString)
                }
                // Refresh counts
                await loadLikeStatus()
                await loadLikeCount()
                await MainActor.run { isLoadingLike = false }
            } catch {
                // Revert
                await MainActor.run {
                    isLiked = wasLiked
                    likeCount += wasLiked ? 1 : -1
                    isLoadingLike = false
                    // Revert social state manager on error
                    socialStateManager.updateDiscoveryLikeState(
                        for: discovery.id.uuidString,
                        isLiked: wasLiked,
                        likeCount: likeCount
                    )
                }
            }
        }
    }

    private func toggleRepost() {
        guard !isLoadingRepost else { return }
        isLoadingRepost = true

        let wasReposted = isReposted
        // Optimistic update
        isReposted.toggle()
        repostCount += isReposted ? 1 : -1
        
        // Update social state manager immediately for optimistic UI
        socialStateManager.updateDiscoveryRepostState(
            for: discovery.id.uuidString,
            isReposted: isReposted,
            repostCount: repostCount
        )

        Task {
            do {
                if wasReposted {
                    try await RepostService.shared.deleteRepost(contentType: .discovery, contentId: discovery.id)
                } else {
                    try await RepostService.shared.createRepost(contentType: .discovery, contentId: discovery.id)
                }

                // Refresh counts
                let count = try await RepostService.shared.getRepostCount(contentType: .discovery, contentId: discovery.id)
                await MainActor.run {
                    self.repostCount = count
                    self.isLoadingRepost = false
                }
            } catch {
                // Revert on error
                await MainActor.run {
                    self.isReposted = wasReposted
                    self.repostCount += wasReposted ? 1 : -1
                    self.isLoadingRepost = false
                    // Revert social state manager on error
                    socialStateManager.updateDiscoveryRepostState(
                        for: discovery.id.uuidString,
                        isReposted: wasReposted,
                        repostCount: repostCount
                    )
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
                // Update social state manager
                socialStateManager.updateDiscoveryLikeState(
                    for: discovery.id.uuidString,
                    isLiked: liked,
                    likeCount: likeCount
                )
            }
        } catch {
        }
    }

    private func loadLikeCount() async {
        do {
            let count = try await discoveryService.getLikeCount(for: discovery.id.uuidString)
            await MainActor.run { 
                likeCount = count
                // Update social state manager
                socialStateManager.updateDiscoveryLikeState(
                    for: discovery.id.uuidString,
                    isLiked: isLiked,
                    likeCount: count
                )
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
        }
    }

    private func loadRepostStatus() async {
        do {
            let reposted = try await RepostService.shared.hasReposted(contentType: .discovery, contentId: discovery.id)
            await MainActor.run { 
                isReposted = reposted
                // Update social state manager
                socialStateManager.updateDiscoveryRepostState(
                    for: discovery.id.uuidString,
                    isReposted: reposted,
                    repostCount: repostCount
                )
            }
        } catch {
        }
    }

    private func loadRepostCount() async {
        do {
            let count = try await RepostService.shared.getRepostCount(contentType: .discovery, contentId: discovery.id)
            await MainActor.run { 
                repostCount = count
                // Update social state manager
                socialStateManager.updateDiscoveryRepostState(
                    for: discovery.id.uuidString,
                    isReposted: isReposted,
                    repostCount: count
                )
            }
        } catch {
        }
    }

    private var cardBackground: Color {
        colorScheme == .dark ? Color(.secondarySystemBackground) : Color(.systemBackground)
    }

    private var shadowColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.08)
    }
}

#Preview {
    // Provide simple dummy data for preview
    let dummySong = Song(id: UUID(), title: "Sample Song", artist: "Sample Artist", album: "Album", albumArtUrl: "", duration: 200, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil, about: nil)
    let discoveryId = UUID()
    let dummyDiscovery = Discovery(
        id: discoveryId,
        userId: UUID().uuidString,
        itemType: "song",
        itemId: dummySong.id.uuidString,
        title: dummySong.title,
        artist: dummySong.artist,
        album: dummySong.album,
        message: "Check this out!",
        metadata: nil,
        createdAt: Date(),
        user: nil
    )
    let dummyProfile = Profile(id: UUID().uuidString, username: "john", display_name: "John", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil)
    FeedDiscoveryCompactCard(discovery: dummyDiscovery, profile: dummyProfile)
        .previewLayout(.sizeThatFits)
        .padding()
} 