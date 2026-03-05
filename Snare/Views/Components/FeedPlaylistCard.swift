import SwiftUI
import Combine

/// A lightweight playlist post card for the feed, mirroring FeedReviewCard structure
struct FeedPlaylistCard: View {
    let favorite: UserFavorite
    let profile: Profile?
    var showShadow: Bool = true
    var showBackground: Bool = true
    var onUserTapped: (() -> Void)? = nil
    var onCardTapped: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    var onReport: (() -> Void)? = nil
    var reposter: Profile? = nil

    @Environment(\.colorScheme) private var colorScheme

    // Social state & local
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var isLoadingLike = false
    @State private var isReposted = false
    @State private var repostCount = 0
    @State private var isLoadingRepost = false
    @State private var showOptionsSheet = false
    @State private var showReportSheet = false
    @StateObject private var supabaseService = SupabaseService.shared
    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @StateObject private var socialStateManager = SocialStateManager.shared

    // Derived playlist values from favorite
    private var playlistName: String { favorite.title ?? "Untitled Playlist" }
    private var playlistOwner: String { favorite.artist ?? "" }
    private var playlistArtworkUrl: String? {
        guard let meta = favorite.itemMetadata,
              let data = meta.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return (json["artworkUrl"] as? String) ?? (json["playlistArtworkUrl"] as? String)
    }
    private var playlistTrackCount: Int {
        guard let meta = favorite.itemMetadata,
              let data = meta.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return 0 }
        return (json["trackCount"] as? Int) ?? 0
    }
    private var platformName: String? {
        guard let meta = favorite.itemMetadata,
              let data = meta.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return (json["platform"] as? String)
    }

    // Creator check
    private var isCurrentUserCreator: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id else { return false }
        return favorite.userId.lowercased() == currentUserId.uuidString.lowercased()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let reposter = reposter {
                RepostHeader(reposter: reposter)
                    .padding(.bottom, 4)
            }

            mainContent
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.md)
        .appCardStyle(colorScheme: colorScheme, showBackground: showBackground, showShadow: showShadow)
        .contentShape(Rectangle())
        .onTapGesture { onCardTapped?() }
        .contextMenu {
            if isCurrentUserCreator {
                Button(role: .destructive) { onDelete?() } label: { Label("Delete Post", systemImage: "trash") }
            } else {
                Button { showReportSheet = true } label: { Label("Report", systemImage: "exclamationmark.bubble") }
            }
        }
        .onAppear(perform: loadSocialData)
        .onReceive(socialStateManager.reviewStatePublisher(for: favorite.id.uuidString)) { state in
            isLiked = state.isLiked
            likeCount = state.likeCount
            isReposted = state.isReposted
            repostCount = state.repostCount
            commentCount = state.commentCount
        }
    }

    private var mainContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerRow

            HStack(alignment: .center, spacing: 12) {
                // Artwork
                ArtworkView(item: .playlist(name: playlistName, url: playlistArtworkUrl))
                    .frame(width: 120, height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                // Info
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(playlistName)
                            .appTextStyle(.headline)
                            .fontWeight(.bold)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    if !playlistOwner.isEmpty {
                        Text("by \(playlistOwner)")
                            .appTextStyle(.body)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    HStack(spacing: 8) {
                        if playlistTrackCount > 0 {
                            Label("\(playlistTrackCount) tracks", systemImage: "music.note.list")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                        if let platform = platformName {
                            Text(platformDisplay(platform))
                                .appTextStyle(.footnote)
                                .foregroundColor(.blue)
                                .fontWeight(.medium)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Social bar
            FeedSocialBar(
                commentCount: commentCount,
                repostCount: repostCount,
                likeCount: likeCount,
                isLiked: isLiked,
                isReposted: isReposted,
                isLoadingLike: isLoadingLike,
                isLoadingRepost: isLoadingRepost,
                onComment: {
                    Task.detached { try? await ReviewCommentService.shared.prefetchComments(for: favorite.id.uuidString) }
                    onCardTapped?()
                },
                onRepost: { toggleRepost() },
                onLike: toggleLike,
                onShare: { onCardTapped?() }
            )
        }
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            if let userID = UUID(uuidString: profile?.id ?? "") {
                if let onUserTapped = onUserTapped {
                    Button(action: onUserTapped) {
                        ProfileAvatar(
                            avatarUrl: profile?.avatar_url,
                            size: 24
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    NavigationLink(destination: ProfileNavigationHelper.profileView(for: userID, showCustomNavBar: true)) {
                        ProfileAvatar(
                            avatarUrl: profile?.avatar_url,
                            size: 24
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            } else {
                ProfileAvatar(
                    avatarUrl: profile?.avatar_url,
                    size: 24
                )
            }
            if let name = profile?.displayName ?? profile?.username {
                if let userID = UUID(uuidString: profile?.id ?? "") {
                    if let onUserTapped = onUserTapped {
                        Button(action: onUserTapped) {
                            Text(name)
                                .appTextStyle(.secondary)
                                .lineLimit(1)
                        }
                        .buttonStyle(PlainButtonStyle())
                    } else {
                        NavigationLink(destination: ProfileNavigationHelper.profileView(for: userID, showCustomNavBar: true)) {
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
            }
            Spacer()
            Text(favorite.createdAt.smartTimeAgoDisplay())
                .appTextStyle(.caption)
                .foregroundColor(.secondary)
        }
    }

    private func loadSocialData() {
        Task {
            do {
                let liked = try await supabaseService.hasLikedReview(favorite.id.uuidString)
                let likes = try await supabaseService.getLikeCount(for: favorite.id.uuidString)
                let comments = try await reviewCommentService.getCommentCount(for: favorite.id.uuidString)
                await MainActor.run {
                    isLiked = liked
                    likeCount = likes
                    commentCount = comments
                    socialStateManager.updateReviewState(
                        for: favorite.id.uuidString,
                        state: SocialStateManager.SocialState(
                            isLiked: liked,
                            likeCount: likes,
                            isReposted: isReposted,
                            repostCount: repostCount,
                            commentCount: comments
                        )
                    )
                }
            } catch {
                print("[FeedPlaylistCard] Failed to load social state: \(error)")
            }
            await loadRepostStatus()
            await loadRepostCount()
        }
    }

    private func loadRepostStatus() async {
        do {
            let reposted = try await RepostService.shared.hasReposted(contentType: .review, contentId: favorite.id)
            await MainActor.run {
                isReposted = reposted
                socialStateManager.updateReviewRepostState(
                    for: favorite.id.uuidString,
                    isReposted: reposted,
                    repostCount: repostCount
                )
            }
        } catch {
            print("[FeedPlaylistCard] Failed to load repost status: \(error)")
        }
    }

    private func loadRepostCount() async {
        do {
            let count = try await RepostService.shared.getRepostCount(contentType: .review, contentId: favorite.id)
            await MainActor.run {
                repostCount = count
                socialStateManager.updateReviewRepostState(
                    for: favorite.id.uuidString,
                    isReposted: isReposted,
                    repostCount: count
                )
            }
        } catch {
            print("[FeedPlaylistCard] Failed to load repost count: \(error)")
        }
    }

    private func toggleLike() {
        guard !isLoadingLike else { return }
        isLoadingLike = true
        let prev = isLiked
        isLiked.toggle()
        likeCount += isLiked ? 1 : -1
        socialStateManager.updateReviewLikeState(
            for: favorite.id.uuidString,
            isLiked: isLiked,
            likeCount: likeCount
        )
        Task {
            do {
                if prev {
                    try await supabaseService.unlikeReview(favorite.id.uuidString)
                } else {
                    try await supabaseService.likeReview(favorite.id.uuidString)
                }
                await MainActor.run { isLoadingLike = false }
            } catch {
                await MainActor.run {
                    isLiked = prev
                    likeCount += prev ? 1 : -1
                    isLoadingLike = false
                    socialStateManager.updateReviewLikeState(
                        for: favorite.id.uuidString,
                        isLiked: prev,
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
        isReposted.toggle()
        repostCount += isReposted ? 1 : -1
        socialStateManager.updateReviewRepostState(
            for: favorite.id.uuidString,
            isReposted: isReposted,
            repostCount: repostCount
        )
        Task {
            do {
                if wasReposted {
                    try await RepostService.shared.deleteRepost(contentType: .review, contentId: favorite.id)
                } else {
                    try await RepostService.shared.createRepost(contentType: .review, contentId: favorite.id)
                }
                await loadRepostStatus()
                await loadRepostCount()
                await MainActor.run { isLoadingRepost = false }
            } catch {
                await MainActor.run {
                    isReposted = wasReposted
                    repostCount += wasReposted ? 1 : -1
                    isLoadingRepost = false
                    socialStateManager.updateReviewRepostState(
                        for: favorite.id.uuidString,
                        isReposted: wasReposted,
                        repostCount: repostCount
                    )
                }
            }
        }
    }

    private func platformDisplay(_ platform: String) -> String {
        switch platform.lowercased() {
        case "spotify": return "Spotify"
        case "apple_music", "applemusic", "apple music": return "Apple Music"
        default: return platform.capitalized
        }
    }

}
