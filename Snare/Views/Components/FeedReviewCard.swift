import SwiftUI
import UIKit
import Combine

/// A lightweight review card optimised for feed usage.
/// Emphasises the media artwork and title; user avatar is a small overlay.
struct FeedReviewCard: View {
    let favorite: UserFavorite
    let profile: Profile?
    var showShadow: Bool = true // NEW: control whether the card draws its shadow
    var showBackground: Bool = true // NEW: control whether the card draws background/corners
    var onUserTapped: (() -> Void)? = nil
    var onCardTapped: (() -> Void)? = nil
    var onAlbumArtTapped: (() -> Void)? = nil
    var onCommentTapped: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    var onReport: (() -> Void)? = nil
    var reposter: Profile? = nil // Add this line
    // Removed options sheet button per design request

    // Simplified: no per-view artist URL cache; resolution centralized via ArtworkService
    
    // Animation state for deletion
    @State private var isDeleting = false
    @State private var deleteScale: CGFloat = 1.0
    @State private var deleteRotation: Double = 0.0
    @State private var deleteOpacity: Double = 1.0

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.heroNamespace) private var heroNamespace

    // Extract title/artist
    private var title: String {
        favorite.title ?? "Unknown"
    }

    // MARK: - Share helpers
    private func presentSystemShare() {
        let text = "Check out this review on Snare"
        let url = URL(string: "https://snaremusic.app/review/\(favorite.id.uuidString)")
        var items: [Any] = [text]
        if let url = url { items.append(url) }
        let activityVC = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let win = scene.windows.first { win.rootViewController?.present(activityVC, animated: true) }
    }

    private func generateShareImage() async -> UIImage? {
        // Reuse the same prefetching approach as VisualReviewShareSheet for reliability
        async let artwork: UIImage? = prefetchArtwork()
        async let avatar: UIImage? = prefetchAvatar()
        let (artImg, avaImg) = await (artwork, avatar)
        return await ShareableReviewCard(
            favorite: favorite,
            profile: profile,
            cardSize: CGSize(width: 1080, height: 1920),
            preloadedArtwork: artImg,
            preloadedAvatar: avaImg
        ).asUIImage(size: CGSize(width: 1080, height: 1920))
    }

    private func shareToInstagram() async {
        guard let image = await generateShareImage() else {
            print("[FeedReviewCard] Failed to generate image for Instagram share")
            return
        }
        let bundleId = Bundle.main.bundleIdentifier ?? ""
        let png = image.pngData()
        let jpeg = image.jpegData(compressionQuality: 0.9)
        let link = URL(string: "https://snaremusic.app/review/\(favorite.id.uuidString)")
        let jpegBytes = jpeg?.count ?? 0
        let hasAppId = ((Bundle.main.object(forInfoDictionaryKey: "FacebookAppID") as? String).map { !$0.isEmpty } ?? false)
        print("[FeedReviewCard] IG payload bytes=\(jpegBytes) link=\(link?.absoluteString ?? "nil") appIdPresent=\(hasAppId)")
        var item: [String: Any] = [
            "com.instagram.sharedSticker.backgroundTopColor": "#111111",
            "com.instagram.sharedSticker.backgroundBottomColor": "#000000"
        ]
        if let jpeg = jpeg { item["com.instagram.sharedSticker.backgroundImage"] = jpeg }
        if let link = link { item["com.instagram.sharedSticker.contentURL"] = link.absoluteString }
        let infoPlistAppId = Bundle.main.object(forInfoDictionaryKey: "FacebookAppID") as? String
        let resolvedAppId = (infoPlistAppId?.isEmpty == false) ? infoPlistAppId! : "4085067598477084"
        if !resolvedAppId.isEmpty {
            print("[FeedReviewCard] Using FacebookAppID=\(resolvedAppId == infoPlistAppId ? resolvedAppId : "<fallback>")")
            item["com.instagram.sharedSticker.appID"] = resolvedAppId
        }
        print("[FeedReviewCard] Setting pasteboard with expiration 300s")
        UIPasteboard.general.setItems([item], options: [.expirationDate: Date().addingTimeInterval(300)])
        // Try multiple URL schemes for better reliability
        if var comps = URLComponents(string: "instagram-stories://share") {
            if !bundleId.isEmpty { comps.queryItems = [URLQueryItem(name: "source_application", value: bundleId)] }
            if let url = comps.url {
                let canOpen = UIApplication.shared.canOpenURL(url)
                print("[FeedReviewCard] canOpen instagram-stories://share -> \(canOpen)")
                if canOpen {
                    let opened = await UIApplication.shared.open(url, options: [:])
                    print("[FeedReviewCard] open instagram-stories://share opened=\(opened)")
                    if opened { return }
                }
            }
        }
        if let url = URL(string: "instagram://story-camera") {
            let canOpen = UIApplication.shared.canOpenURL(url)
            print("[FeedReviewCard] canOpen instagram://story-camera -> \(canOpen)")
            if canOpen {
                let opened = await UIApplication.shared.open(url, options: [:])
                print("[FeedReviewCard] open instagram://story-camera opened=\(opened)")
                if opened { return }
            }
        }
        if let url = URL(string: "instagram://app") {
            let canOpen = UIApplication.shared.canOpenURL(url)
            print("[FeedReviewCard] canOpen instagram://app -> \(canOpen)")
            if canOpen {
                let opened = await UIApplication.shared.open(url, options: [:])
                print("[FeedReviewCard] open instagram://app opened=\(opened)")
                if opened { return }
            }
        }
        if let storeUrl = URL(string: "itms-apps://itunes.apple.com/app/instagram/id389801252") {
            let canOpen = UIApplication.shared.canOpenURL(storeUrl)
            print("[FeedReviewCard] canOpen App Store -> \(canOpen)")
            if canOpen {
                print("[FeedReviewCard] Opening App Store fallback for Instagram")
                _ = await UIApplication.shared.open(storeUrl, options: [:])
                return
            }
        }
        presentSystemShare()
    }

    // MARK: - Prefetch helpers (re-introduced to match VisualReviewShareSheet)
    private func prefetchArtwork() async -> UIImage? {
        if favorite.itemType == "song", let song = favorite.toSong(), let url = song.artworkURL {
            do { let (data, _) = try await URLSession.shared.data(from: url); return UIImage(data: data) } catch { return nil }
        }
        if favorite.itemType == "album", let album = favorite.toAlbum(), let url = URL(string: album.artworkUrl) {
            do { let (data, _) = try await URLSession.shared.data(from: url); return UIImage(data: data) } catch { return nil }
        }
        if favorite.itemType == "artist" {
            let artistName = favorite.artist ?? favorite.title ?? favorite.itemId
            let urlString = await ArtistArtworkService.shared.getArtworkUrl(for: artistName)
            if let url = URL(string: urlString) {
                do { let (data, _) = try await URLSession.shared.data(from: url); return UIImage(data: data) } catch { return nil }
            }
        }
        return nil
    }

    private func prefetchAvatar() async -> UIImage? {
        if let avatar = profile?.avatar_url, let url = URL(string: avatar) {
            do { let (data, _) = try await URLSession.shared.data(from: url); return UIImage(data: data) } catch { return nil }
        }
        return nil
    }
    private var subtitle: String {
        favorite.artist ?? ""
    }
    private var customReviewTitle: String? {
        guard let meta = favorite.itemMetadata, let data = meta.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let t = json["reviewTitle"] as? String, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return t
    }
    
    // Check if current user is the creator
    private var isCurrentUserCreator: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id else { return false }
        let reviewUserIdLower = favorite.userId.lowercased()
        let currentIdLower = currentUserId.uuidString.lowercased()
        return reviewUserIdLower == currentIdLower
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
        // Bubble burst animation modifiers
        .scaleEffect(deleteScale)
        .rotationEffect(.degrees(deleteRotation))
        .opacity(deleteOpacity)
        .onTapGesture { 
            print("[FeedReviewCard] Card tapped reviewId=\(favorite.id.uuidString)")
            // Navigate to detail view
            onCardTapped?() 
        }
        .onLongPressGesture(minimumDuration: 0.5) {
            if isCurrentUserCreator {
                showOptionsSheet = true
            } else {
            }
        }
        .contextMenu {
            if isCurrentUserCreator {
                Button(role: .destructive) {
                    animatedDelete()
                } label: {
                    Label("Delete Review", systemImage: "trash")
                }
            } else {
                Button {
                    showReportSheet = true
                } label: {
                    Label("Report Review", systemImage: "exclamationmark.bubble")
                }
            }
        }
        .onAppear(perform: loadSocialData)
        .onReceive(socialStateManager.reviewStatePublisher(for: favorite.id.uuidString)) { state in
            // Update local state from social state manager
            isLiked = state.isLiked
            likeCount = state.likeCount
            isReposted = state.isReposted
            repostCount = state.repostCount
            commentCount = state.commentCount
        }
        .sheet(isPresented: $showOptionsSheet) {
            ReviewOptionsSheet(
                isCurrentUserCreator: isCurrentUserCreator,
                onDelete: { 
                    animatedDelete()
                },
                onReport: { 
                    showReportSheet = true
                }
            )
        }
        .sheet(isPresented: $showReportSheet) {
            ReportSheet(
                contentType: .review(id: favorite.id),
                onDismiss: {
                    showReportSheet = false
                }
            )
        }
        .sheet(isPresented: $showNativeShareSheet) {
            NativeShareSheet(
                favorite: favorite,
                profile: profile,
                onDismiss: {
                    showNativeShareSheet = false
                },
                onShareToDMs: { recipient in
                    pendingDMRecipient = recipient
                    showDMComposer = true
                }
            )
            .presentationDetents([.fraction(0.35), .medium, .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showDMComposer) {
            if let recipient = pendingDMRecipient {
                DMReviewComposerSheet(recipient: recipient, review: favorite) { _ in }
            }
        }
    }
    
    // MARK: - Computed Views
    private var mainContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top row - Profile info
            headerRow
            
            // Middle row - Album art and rating
            HStack(alignment: .center, spacing: 12) {
                // Left side - Album art
                artworkSection
                
                // Right side - Music info and rating
                VStack(alignment: .leading, spacing: 8) {
                    // Music info
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(title)
                                .appTextStyle(.headline)
                                .fontWeight(.bold)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            if favorite.itemType == "song", (favorite.song?.isExplicit ?? false) {
                                Text("E")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 2)
                                    .background(Color.gray.opacity(0.7))
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                            }
                        }
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .appTextStyle(.body)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .multilineTextAlignment(.leading)
                        }
                        
                        // Content type indicator below artist name
                        if favorite.itemType == "song" || favorite.itemType == "album" {
                            Text(favorite.itemType == "song" ? "Song" : "Album")
                                .appTextStyle(.footnote)
                                .foregroundColor(.blue)
                                .fontWeight(.medium)
                        }
                    }
                    
                    // Rating aligned with center of album art
                    if let rating = favorite.rating, rating > 0 {
                        InlineStarRating(rating: rating)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            
            // Bottom section - Review text and action buttons (full width)
            VStack(alignment: .leading, spacing: 8) {
                // Review text
                if let snippet = reviewSnippet {
                    VStack(alignment: .leading, spacing: 4) {
                        if let t = customReviewTitle {
                            Text(t)
                                .appTextStyle(.body)
                                .fontWeight(.bold)
                                .foregroundColor(.primary)
                        }
                        do {
                            let full = favorite.review ?? ""
                            let textToShow = isExpanded ? full : snippet
                            let attributed = AttributedString(markdownPreservingWhitespace: textToShow)
                            Text(attributed)
                                .foregroundColor(.primary)
                                .lineLimit(nil)
                                .multilineTextAlignment(.leading)
                        }
                        
                        // Show more/less button
                        if let fullReview = favorite.review, fullReview.count > 280 {
                            Button(action: {
                                withAnimation(.snareStateChange) {
                                    isExpanded.toggle()
                                }
                            }) {
                                Text(isExpanded ? "Show less" : "Show more")
                                    .appTextStyle(.caption)
                                    .foregroundColor(.blue)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                }

                // Social bar - Full width
                FeedSocialBar(
                    commentCount: commentCount,
                    repostCount: repostCount,
                    likeCount: likeCount,
                    isLiked: isLiked,
                    isReposted: isReposted,
                    isLoadingLike: isLoadingLike,
                    isLoadingRepost: isLoadingRepost,
                    onComment: {
                        Task.detached {
                            try? await ReviewCommentService.shared.prefetchComments(for: favorite.id.uuidString)
                        }
                        onCommentTapped?() ?? onCardTapped?()
                    },
                    onRepost: { toggleRepost() },
                    onLike: toggleLike,
                    onShare: { showNativeShareSheet = true }
                )
            }
        }
    }
    
    private var headerRow: some View {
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
                    NavigationLink(destination: ProfileNavigationHelper.profileView(for: userID, showCustomNavBar: true)) {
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
            
            // Top right corner - Timestamp and content type
            VStack(alignment: .trailing, spacing: 2) {
                Text(favorite.createdAt.smartTimeAgoDisplay())
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
    
    @ViewBuilder
    private func artworkWithHero(_ artwork: some View, id heroId: String) -> some View {
        if let ns = heroNamespace {
            artwork
                .aspectRatio(contentMode: .fill)
                .matchedGeometryEffect(id: heroId, in: ns)
        } else {
            artwork
                .aspectRatio(contentMode: .fill)
        }
    }

    private var artworkSection: some View {
        ZStack(alignment: .topLeading) {
            if favorite.itemType == "song", let song = favorite.toSong() {
                artworkWithHero(ArtworkView(item: .song(song)), id: "artwork-song-\(song.id)")
            } else if favorite.itemType == "album", let album = favorite.toAlbum() {
                artworkWithHero(ArtworkView(item: .album(name: album.title, artist: album.artist, url: album.artworkUrl)), id: "artwork-album-\(album.id)")
            } else if favorite.itemType == "artist" {
                let artistName = favorite.artist ?? favorite.title ?? favorite.itemId
                artworkWithHero(ArtworkView(item: .artist(name: artistName, url: nil)), id: "artwork-artist-\(artistName)")
            } else {
                Color(.secondarySystemBackground)
            }
        }
        .frame(width: 120, height: 120)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: Social state & buttons
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var isLoadingLike = false
    @State private var isReposted = false
    @State private var repostCount = 0
    @State private var isLoadingRepost = false
    @State private var showOptionsSheet = false
    @State private var showReportSheet = false
    @State private var showNativeShareSheet = false
    @State private var showDMComposer = false
    @State private var pendingDMRecipient: Profile? = nil
    @State private var cancellables: Set<AnyCancellable> = []
    @State private var showFullReview = false
    @State private var isExpanded = false // NEW: Track if review is expanded
    @StateObject private var supabaseService = SupabaseService.shared
    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @StateObject private var socialStateManager = SocialStateManager.shared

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
                    // Update social state manager with initial data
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
                print("[FeedReviewCard] Failed to load social state: \(error)")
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
                // Update social state manager
                socialStateManager.updateReviewRepostState(
                    for: favorite.id.uuidString,
                    isReposted: reposted,
                    repostCount: repostCount
                )
            }
        } catch {
        }
    }
    
    private func loadRepostCount() async {
        do {
            let count = try await RepostService.shared.getRepostCount(contentType: .review, contentId: favorite.id)
            await MainActor.run { 
                repostCount = count
                // Update social state manager
                socialStateManager.updateReviewRepostState(
                    for: favorite.id.uuidString,
                    isReposted: isReposted,
                    repostCount: count
                )
            }
        } catch {
        }
    }

    private func toggleLike() {
        guard !isLoadingLike else { return }
        isLoadingLike = true
        let prev = isLiked
        isLiked.toggle()
        likeCount += isLiked ? 1 : -1
        
        // Update social state manager immediately for optimistic UI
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
                    // Revert social state manager on error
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
        
        // Optimistic UI update
        isReposted.toggle()
        repostCount += isReposted ? 1 : -1
        
        // Update social state manager immediately for optimistic UI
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
                    // Revert social state manager on error
                    socialStateManager.updateReviewRepostState(
                        for: favorite.id.uuidString,
                        isReposted: wasReposted,
                        repostCount: repostCount
                    )
                }
            }
        }
    }
    
    // MARK: - Animated Deletion
    private func animatedDelete() {
        guard !isDeleting else { return } // Prevent multiple triggers
        
        // Phase 1: Bubble expand with flash (0.15s)
        withAnimation(.easeOut(duration: 0.15)) {
            deleteScale = 1.2
            deleteRotation = 8.0
            deleteOpacity = 1.3 // Brief bright flash
        }
        
        // Phase 2: Quick opacity correction (0.05s delay)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.easeOut(duration: 0.05)) {
                deleteOpacity = 0.9
            }
        }
        
        // Phase 3: Burst collapse (0.4s delay)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            withAnimation(.snareDeleteCollapse) {
                isDeleting = true
                deleteScale = 0.0
                deleteRotation = 45.0
                deleteOpacity = 0.0
            }
        }
        
        // Phase 4: Trigger data removal early (animation will continue)
        // This allows the optimistic deletion to work while animation finishes
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            onDelete?()
        }
    }

    private var reviewSnippet: String? {
        guard let text = favorite.review, !text.isEmpty else { return nil }
        // return first 280 chars
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 280 { return trimmed }
        return String(trimmed.prefix(277)) + "…"
    }

    private func formatRating(_ rating: Double) -> String {
        let rounded = round(rating * 10) / 10 // Round to 1 decimal place
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(rounded))"
        } else {
            return String(format: "%.1f", rounded)
        }
    }

}

 
