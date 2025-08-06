import SwiftUI
import Kingfisher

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

    // Local cache for artist artwork URL so we can reuse KFImage like albums
    @State private var artistArtworkUrl: String = ""
    
    // Animation state for deletion
    @State private var isDeleting = false
    @State private var deleteScale: CGFloat = 1.0
    @State private var deleteRotation: Double = 0.0
    @State private var deleteOpacity: Double = 1.0

    @Environment(\.colorScheme) private var colorScheme

    // Extract title/artist
    private var title: String {
        favorite.title ?? "Unknown"
    }
    private var subtitle: String {
        favorite.artist ?? ""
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
            
            VStack(alignment: .leading, spacing: 8) {
                // Header row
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
                    }
                    Spacer()
                    Text(favorite.createdAt.smartTimeAgoDisplay())
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                }

                HStack(spacing: 12) {
                    // Artwork with rating overlay
                    ZStack(alignment: .topLeading) {
                        // Artwork content
                        if favorite.itemType == "song", let song = favorite.toSong() {
                            MusicArtworkView(song: song)
                                .aspectRatio(contentMode: .fill)
                        } else if favorite.itemType == "album", let album = favorite.toAlbum() {
                            KFImage(URL(string: album.artworkUrl))
                                .placeholder {
                                    Color(.secondarySystemBackground)
                                }
                                .fade(duration: 0.25)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else if favorite.itemType == "artist" {
                            // Always use ArtistArtworkView to ensure trimming/cropping logic runs
                            ArtistArtworkView(artistName: favorite.artist ?? favorite.title ?? favorite.itemId, artworkUrl: artistArtworkUrl.isEmpty ? nil : artistArtworkUrl)
                                .aspectRatio(contentMode: .fill)
                                .task {
                                    // Fetch artwork URL once and store for cache hit on re-render
                                    if artistArtworkUrl.isEmpty {
                                        let url = await ArtistArtworkService.shared.getArtworkUrl(for: favorite.artist ?? favorite.title ?? favorite.itemId)
                                        if !url.isEmpty {
                                            artistArtworkUrl = url
                                        }
                                    }
                                }
                        } else {
                            Color(.secondarySystemBackground)
                                .onAppear {
                                }
                        }
                        // Star rating overlay
                        if let rating = favorite.rating, rating > 0 {
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 10))
                                    .foregroundColor(.yellow)
                                Text(formatRating(rating))
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color.black.opacity(0.7))
                            .cornerRadius(8)
                            // Consistent 6pt inset now that all artwork is square
                            .padding(6)
                        }
                    }
                    .frame(width: 120, height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .onTapGesture {
                        onAlbumArtTapped?()
                    }
                    // Details column
                    VStack(alignment: .leading, spacing: 6) {
                        // (username/timestamp moved to headerRow)

                        // Title & Artist
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title)
                                .appTextStyle(.body)
                                .lineLimit(1)
                            if !subtitle.isEmpty {
                                Text(subtitle)
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }

                        // Review snippet if available
                        if let snippet = reviewSnippet {
                            Text(snippet)
                                .appTextStyle(.secondary)
                                .foregroundColor(.primary)
                                .lineLimit(2)
                        }

                        // Social bar
                        // Align buttons with equal spacing across the full width, matching Discovery layout
                        HStack {
                            commentButton
                            Spacer()
                            repostButton
                            Spacer()
                            likeButton
                            Spacer()
                            shareButton
                        }
                        .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
                
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(showBackground ? cardBackground : Color.clear)
        .cornerRadius(showBackground ? 16 : 0)
        .shadow(color: showShadow ? shadowColor : .clear, radius: showShadow ? 4 : 0, x: 0, y: 2)
        .contentShape(Rectangle())
        // Bubble burst animation modifiers
        .scaleEffect(deleteScale)
        .rotationEffect(.degrees(deleteRotation))
        .opacity(deleteOpacity)
        .onTapGesture { 
            // Prefetch comments to speed up detail view
            Task.detached {
                try? await ReviewCommentService.shared.prefetchComments(for: favorite.id.uuidString)
            }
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
            ReportReviewSheet(
                review: favorite,
                onDismiss: {
                    showReportSheet = false
                }
            )
        }
        .sheet(isPresented: $showShareSheet) {
            ReviewShareSheet(
                review: favorite,
                onDismiss: {
                    showShareSheet = false
                }
            )
        }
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
    @StateObject private var supabaseService = SupabaseService.shared
    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @StateObject private var socialStateManager = SocialStateManager.shared
    @State private var showShareSheet = false

    private var likeButton: some View {
        Button(action: toggleLike) {
            HStack(spacing: 4) {
                if isLoadingLike {
                    ProgressView().scaleEffect(0.5)
                } else {
                    Image(systemName: isLiked ? "heart.fill" : "heart")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(isLiked ? .red : .secondary)
                }
                
                if likeCount > 0 && !isLoadingLike {
                    Text("\(likeCount)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(isLiked ? .red : .secondary)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            .scaleEffect(1.0)
            .animation(.easeInOut(duration: 0.1), value: isLiked)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var commentButton: some View {
        Button(action: { 
            // Prefetch comments before opening detail view
            Task.detached {
                try? await ReviewCommentService.shared.prefetchComments(for: favorite.id.uuidString)
            }
            onCommentTapped?() ?? onCardTapped?() 
        }) {
            HStack(spacing: 4) {
                Image(systemName: "message")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                
                if commentCount > 0 {
                    Text("\(commentCount)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var repostButton: some View {
        Button(action: { toggleRepost() }) {
            HStack(spacing: 4) {
                                        Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(isReposted ? .blue : .secondary)
                
                if repostCount > 0 {
                    Text("\(repostCount)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(isReposted ? .blue : .secondary)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            .scaleEffect(1.0)
            .animation(.easeInOut(duration: 0.1), value: isReposted)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var shareButton: some View {
        Button(action: { showShareSheet = true }) {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.secondary)
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
        }
        .buttonStyle(PlainButtonStyle())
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
            } catch {}
            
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
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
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
        // return first 80 chars
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 80 { return trimmed }
        return String(trimmed.prefix(77)) + "…"
    }

    private func formatRating(_ rating: Double) -> String {
        let rounded = round(rating * 10) / 10 // Round to 1 decimal place
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(rounded))"
        } else {
            return String(format: "%.1f", rounded)
        }
    }

    private var cardBackground: Color {
        colorScheme == .dark ? Color(.secondarySystemBackground) : Color(.systemBackground)
    }

    private var shadowColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.08)
    }
}

// Preview
#if DEBUG
struct FeedReviewCard_Previews: PreviewProvider {
    static var previews: some View {
        let mockSong = Song(id: UUID(), title: "Song Title", artist: "Artist", album: "Album", albumArtUrl: "", duration: 0, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil)
        let mockFav = UserFavorite(
            id: UUID(),
            userId: UUID().uuidString,
            itemType: "song",
            itemId: mockSong.id.uuidString,
            displayOrder: 0,
            createdAt: Date(),
            itemMetadata: nil,
            title: mockSong.title,
            artist: mockSong.artist,
            album: mockSong.album,
            review: nil,
            rating: nil,
            user: nil,
            song: mockSong
        )
        FeedReviewCard(favorite: mockFav, profile: nil)
            .previewLayout(.sizeThatFits)
    }
}
#endif 
