import SwiftUI

/// Card for discovery shares in feed – emphasises artwork with a discovery pill and user overlay.
struct FeedDiscoveryCard: View {
    let discovery: Discovery
    let profile: Profile?
    var showShadow: Bool = true // NEW
    var showBackground: Bool = true // NEW
    var onUserTapped: (() -> Void)? = nil
    var onCardTapped: (() -> Void)? = nil
    var onAlbumArtTapped: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    var onReport: (() -> Void)? = nil

    // MARK: - Helpers
    private var song: Song? { discovery.toSong() }
    private var username: String { profile?.displayName ?? profile?.username ?? "Unknown" }
    private var avatarUrl: String? { profile?.avatar_url }
    private var title: String { song?.title ?? discovery.title ?? "Unknown" }
    private var artist: String { song?.artist ?? discovery.artist ?? "" }
    
    private var isCurrentUserCreator: Bool { socialVM.isCurrentUserCreator }

    // MARK: - Body
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header with user info and discovery pill
            HStack(alignment: .top, spacing: 8) {
                if let url = avatarUrl, let userID = UUID(uuidString: profile?.id ?? "") {
                    NavigationLink(destination: ProfileNavigationHelper.profileView(for: userID)) {
                        HStack(spacing: 8) {
                            ProfileAvatar(
                                avatarUrl: url, 
                                size: 32
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(username)
                                    .appTextStyle(.secondary)
                                    .fontWeight(.semibold)
                                    .foregroundColor(.primary)
                                Text(discovery.createdAt.formatted(date: .abbreviated, time: .omitted))
                                    .appTextStyle(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    HStack(spacing: 8) {
                        if let url = avatarUrl {
                            ProfileAvatar(
                                avatarUrl: url, 
                                size: 32
                            )
                        } else {
                            Image(systemName: "person.circle.fill")
                                .font(.system(size: 32))
                                .foregroundColor(.secondary)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(username)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.primary)
                            Text(discovery.createdAt.formatted(date: .abbreviated, time: .omitted))
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                Spacer()
                
                discoveryPill
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            
            // Artwork with overlay
            if let song = song {
                Button(action: { onAlbumArtTapped?() }) {
                    ZStack(alignment: .topTrailing) {
                        if let ns = heroNamespace {
                            ArtworkView(item: .song(song))
                                .frame(maxWidth: .infinity)
                                .aspectRatio(1, contentMode: .fit)
                                .clipped()
                                .cornerRadius(12)
                                .matchedGeometryEffect(id: "artwork-discovery-\(discovery.id)", in: ns)
                        } else {
                            ArtworkView(item: .song(song))
                                .frame(maxWidth: .infinity)
                                .aspectRatio(1, contentMode: .fit)
                                .clipped()
                                .cornerRadius(12)
                        }
                    }
                }
                .buttonStyle(PlainButtonStyle())
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
            
            // Content
            VStack(alignment: .leading, spacing: 4) {
                // Title and artist
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .appTextStyle(.body)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    if !artist.isEmpty {
                        Text(artist)
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                
                // User's message/comment (if any)
                if let message = discovery.message, !message.isEmpty {
                    Text(message)
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .lineLimit(3)
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, 15)
            .padding(.top, 8)

            // Social bar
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
                onShare: { showShareSheet = true }
            )
            .padding(.horizontal, AppSpacing.md)
        }
        .padding(AppSpacing.md)
        .appCardStyle(colorScheme: colorScheme, showBackground: showBackground, showShadow: showShadow)
        .contentShape(Rectangle())
        .onTapGesture {
            onCardTapped?()
        }
        .onLongPressGesture(minimumDuration: 0.5) {
            if isCurrentUserCreator {
                showOptionsSheet = true
            }
        }
        .contextMenu {
            if isCurrentUserCreator {
                Button(role: .destructive) {
                    onDelete?()
                } label: {
                    Label("Delete Discovery", systemImage: "trash")
                }
            } else {
                Button {
                    showReportSheet = true
                } label: {
                    Label("Report Discovery", systemImage: "exclamationmark.bubble")
                }
            }
        }
        .onAppear {
            Task {
                await socialVM.loadSocialData()
            }
        }
        .sheet(isPresented: $showOptionsSheet) {
            DiscoveryOptionsSheet(
                isCurrentUserCreator: isCurrentUserCreator,
                onDelete: { 
                    onDelete?() 
                },
                onReport: { 
                    showReportSheet = true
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
        .sheet(isPresented: $showShareSheet) {
            DiscoveryShareSheet(
                discovery: discovery,
                onDismiss: {
                    showShareSheet = false
                }
            )
        }
    }

    // MARK: - Subviews
    private var discoveryPill: some View {
        Text("DISCOVERY")
            .font(.caption2.bold())
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                LinearGradient(
                    colors: [Color.purple, Color.indigo],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .clipShape(Capsule())
            .padding(6)
    }

    // MARK: - Social State (shared ViewModel)
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.heroNamespace) private var heroNamespace
    @StateObject private var socialVM: DiscoverySocialViewModel
    @State private var showOptionsSheet = false
    @State private var showReportSheet = false
    @State private var showShareSheet = false

    init(
        discovery: Discovery,
        profile: Profile?,
        showShadow: Bool = true,
        showBackground: Bool = true,
        onUserTapped: (() -> Void)? = nil,
        onCardTapped: (() -> Void)? = nil,
        onAlbumArtTapped: (() -> Void)? = nil,
        onDelete: (() -> Void)? = nil,
        onReport: (() -> Void)? = nil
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
        _socialVM = StateObject(wrappedValue: DiscoverySocialViewModel(discovery: discovery))
    }
} 
