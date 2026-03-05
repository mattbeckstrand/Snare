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

    // Social state (shared ViewModel)
    @StateObject private var socialVM: DiscoverySocialViewModel
    @State private var showOptionsSheet = false
    @State private var showReportSheet = false
    @State private var showLikersSheet = false
    @State private var showShareSheet = false

    private var isCurrentUserCreator: Bool { socialVM.isCurrentUserCreator }

    init(
        discovery: Discovery,
        profile: Profile?,
        showShadow: Bool = true,
        showBackground: Bool = true,
        onUserTapped: (() -> Void)? = nil,
        onCardTapped: (() -> Void)? = nil,
        onAlbumArtTapped: (() -> Void)? = nil,
        onDelete: (() -> Void)? = nil,
        onReport: (() -> Void)? = nil,
        reposter: Profile? = nil
    ) {
        self.discovery = discovery
        self.profile = profile
        self.showShadow = showShadow
        self.showBackground = showBackground
        self.onUserTapped = onUserTapped
        self.onCardTapped = onCardTapped
        self.onAlbumArtTapped = onAlbumArtTapped
        self.onDelete = onDelete
        self.onReport = onReport
        self.reposter = reposter
        _socialVM = StateObject(wrappedValue: DiscoverySocialViewModel(discovery: discovery))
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
        .padding(.horizontal, AppSpacing.md)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.md)
        .appCardStyle(colorScheme: colorScheme, showBackground: showBackground, showShadow: showShadow)
        .onTapGesture { 
            // Prefetch discovery comments to speed up detail view
            Task.detached {
                try? await DiscoveryCommentService.shared.prefetchComments(for: discovery.id.uuidString)
            }
            onCardTapped?() 
        }
        .onAppear {
            Task { await socialVM.loadSocialData() }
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
                .appTextStyle(.caption)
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
                        .appTextStyle(.body)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                    if !artist.isEmpty {
                        Text(artist)
                            .appTextStyle(.caption)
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
        FeedSocialBar(
            commentCount: socialVM.commentCount,
            repostCount: socialVM.repostCount,
            likeCount: socialVM.likeCount,
            isLiked: socialVM.isLiked,
            isReposted: socialVM.isReposted,
            isLoadingLike: socialVM.isLoadingLike,
            isLoadingRepost: socialVM.isLoadingRepost,
            onComment: { onCardTapped?() },
            onRepost: { socialVM.toggleRepost() },
            onLike: { socialVM.toggleLike() },
            onShare: { showShareSheet = true },
            onLikeCountTapped: { showLikersSheet = true }
        )
        .padding(.top, 6)
        .sheet(isPresented: $showLikersSheet) {
            DiscoveryLikersSheet(discoveryId: discovery.id)
        }
    }

    // Social actions are handled by DiscoverySocialViewModel (shared with FeedDiscoveryCard)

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