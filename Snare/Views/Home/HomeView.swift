import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

struct HomeView: View {
    @StateObject private var viewModel = HomeViewModelFactory.create()
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var deepLinkService: DeepLinkService
    @State private var scrollOffset: CGFloat = 0
    @State private var selectedProfileId: String? = nil
    @State private var selectedFeedItem: FeedItem? = nil
    @State private var selectedSongForPreview: Song? = nil
    @State private var showSongReviews = false
    @State private var startingSong: Song? = nil
    @StateObject private var followingMusicVM = FollowingMusicViewModel()

    @StateObject private var newMusicService = NewMusicIndicatorService.shared
    
    // Add a state to trigger following list refresh when new music indicators change
    @State private var shouldRefreshFollowing = false

    
    @State private var selectedReviewItem: FeedItem? = nil
    @State private var autoFocusComposer = false
    @State private var activeReviewForDetail: UserFavorite? = nil
    @State private var activeCommentForDetail: IdentifiableComment? = nil
    @State private var activeProfileIdForDetail: UUID? = nil
    @State private var selectedSongForReview: Song? = nil
    @State private var showReviewModal = false
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedAlbumForDetail: Album? = nil
    @State private var selectedArtistForDetail: String? = nil
    @AppStorage("enableListeningHistory") private var enableListeningHistory = true
    @State private var showingGhostConfirmation = false
    @State private var showDiscoverySheet = false
    @State private var discoveryToShare: (type: String, song: Song?, album: Album?, artist: String?)? = nil
    @State private var showSongSelectionForReview = false
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(.systemBackground).ignoresSafeArea()
                
                ScrollView {
                    LazyVStack(spacing: 0) {
                        headerSection
                            .offset(y: -scrollOffset * 0.05)
                        
                        content
                        
                    }
                }
                .coordinateSpace(name: "scroll")
                .onPreferenceChange(ScrollOffsetPreferenceKey.self) { value in
                    scrollOffset = value
                }
                .refreshable {
                    // Always trigger a lightweight background sync first, so
                    // the feed reflects plays from the last few minutes.
                    await SyncManager.shared.quickSync()
                    await viewModel.refresh(force: true)
                    await NewMusicIndicatorService.shared.updateNewMusicIndicators()
                    await followingMusicVM.loadFollowing()
                    // Preload images for the newly loaded data so avatars show immediately
                    await MainActor.run {
                        preloadCriticalImages()
                    }
                }
                
                // Floating Review Button
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        FrostedCircleButton(systemName: "plus") {
                            showSongSelectionForReview = true
                        }
                        .padding(.trailing, 16)
                        .padding(.bottom, 16) // Much closer to bottom corner
                    }
                }
            }
            .navigationBarHidden(true)
            .onAppear {
                Task {
                    // Load critical feed data first (non-blocking)
                    await viewModel.loadCriticalDataFirst()
                    
                    // Load enhancement data in background (avatars, new music indicators)
                    Task.detached(priority: .background) {
                        await viewModel.loadEnhancementDataInBackground()
                        await followingMusicVM.loadFollowing()
                        
                        // Update new music indicators after everything else
                        await NewMusicIndicatorService.shared.updateNewMusicIndicators()
                        await followingMusicVM.loadFollowing() // Refresh with new music indicators
                        
                        // Preload images for better performance
                        await MainActor.run {
                            preloadCriticalImages()
                        }
                    }
                    
                    // Quick sync if needed (background)
                    if SyncManager.shared.needsSync {
                        Task.detached(priority: .background) {
                            await SyncManager.shared.quickSync()
                        }
                    }
                }
            }
            // Hidden NavigationLink for programmatic profile navigation
            .background(
                NavigationLink(
                    destination: Group {
                        if let profileId = selectedProfileId,
                           let uuid = UUID(uuidString: profileId) {
                            ProfileNavigationHelper.profileView(for: uuid)
                                .environmentObject(authViewModel)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedProfileId != nil },
                        set: { if !$0 { selectedProfileId = nil } }
                    )
                ) {
                    EmptyView()
                }
                .hidden()
            )
        }
        .navigationViewStyle(StackNavigationViewStyle())

        .fullScreenCover(isPresented: $showSongReviews) {
            if let song = startingSong {
                NavigationView {
                    SimpleReviewFeed.songReviews(
                        startingWith: song,
                        title: "Song Reviews",
                        onReviewTapped: { review, profile in
                            // Navigate to the review detail view
                            if let profile = profile {
                                selectedReviewItem = .review(review, profile)
                            }
                        },
                        onAlbumArtTapped: { favorite in
                            // Navigate to ReviewDetailView instead of media detail views
                            if let profile = favorite.user {
                                selectedReviewItem = .review(favorite, profile)
                            }
                        }
                    )
                    .navigationBarHidden(true)
                }
                .navigationViewStyle(StackNavigationViewStyle())
            }
        }

        .sheet(item: $selectedFeedItem) { item in
            switch item {
            case .discovery(let discovery, let profile):
                DiscoveryDetailView(discovery: discovery, profile: profile)
                    .environmentObject(authViewModel)
            default:
                PostDetailSheet(feedItem: item)
                    .environmentObject(authViewModel)
            }
        }
        // Full review detail view in Reels style
        .fullScreenCover(item: $selectedReviewItem, onDismiss: { autoFocusComposer = false }) { item in
            Group {
                switch item {
                case .review(let review, let profile):
                    NavigationView {
                        ReviewDetailView(favorite: review, profile: profile, autoFocus: autoFocusComposer)
                            .environmentObject(authViewModel)
                    }
                case .discovery(let discovery, let profile):
                    NavigationView {
                        DiscoveryDetailView(discovery: discovery, profile: profile)
                            .environmentObject(authViewModel)
                    }
                default:
                    EmptyView()
                }
            }
        }
        // New deep link handlers
        .fullScreenCover(item: $activeReviewForDetail) { review in
            NavigationView {
                ReviewDetailView(favorite: review, profile: review.user)
                    .environmentObject(authViewModel)
            }
        }
        .fullScreenCover(item: $activeCommentForDetail, content: { item in
            NavigationView {
                CommentDetailView(comment: item.comment, parent: item.parent)
                    .environmentObject(authViewModel)
            }
        })
        .fullScreenCover(item: $activeProfileIdForDetail) { userId in
            UserProfileView(
                userID: userId, 
                showCustomNavBar: true, 
                sourceTab: 3 // 3 = Profile/Notifications tab
            )
            .environmentObject(authViewModel)
            .onDisappear {
                print("👤 [HomeView] Profile view disappeared, clearing active profile ID")
                // Ensure the profile ID is cleared when the view disappears
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    if self.activeProfileIdForDetail == userId {
                        print("👤 [HomeView] Clearing active profile ID: \(userId)")
                        self.activeProfileIdForDetail = nil
                    }
                }
            }
        }
        .background(
            ZStack {
                NavigationLink(
                    destination: Group {
                        if let song = selectedSongForDetail {
                            NewSongDetailView(song: song)
                                .environmentObject(authViewModel)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedSongForDetail != nil },
                        set: { if !$0 { selectedSongForDetail = nil } }
                    )
                ) {
                    EmptyView()
                }
                
                NavigationLink(
                    destination: Group {
                        if let album = selectedAlbumForDetail {
                            AlbumDetailView(album: album)
                                .environmentObject(authViewModel)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedAlbumForDetail != nil },
                        set: { if !$0 { selectedAlbumForDetail = nil } }
                    )
                ) {
                    EmptyView()
                }
                
                NavigationLink(
                    destination: Group {
                        if let artist = selectedArtistForDetail {
                            ArtistDetailView(artistName: artist)
                                .environmentObject(authViewModel)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedArtistForDetail != nil },
                        set: { if !$0 { selectedArtistForDetail = nil } }
                    )
                ) {
                    EmptyView()
                }
            }
            .hidden()
        )
        .onReceive(deepLinkService.$activeReview) { reviewInfo in
            guard let (reviewId, profile) = reviewInfo else { return }
            Task {
                if let review = await viewModel.fetchReview(byId: reviewId) {
                    self.activeReviewForDetail = review
                }
            }
        }
        .onReceive(deepLinkService.$activeComment) { commentInfo in
            guard let (comment, parent) = commentInfo else { return }
            self.activeCommentForDetail = IdentifiableComment(comment: comment, parent: parent)
        }
        .onReceive(deepLinkService.$activeProfileID) { profileId in
            print("🔗 [HomeView] Received active profile ID: \(profileId?.uuidString ?? "nil")")
            if let profileId = profileId {
                // Only set the profile ID if it's a valid UUID and not empty
                if profileId != UUID() {
                    print("🔗 [HomeView] Setting active profile ID: \(profileId)")
                    self.activeProfileIdForDetail = profileId
                } else {
                    print("🔗 [HomeView] Ignoring empty UUID for profile navigation")
                }
            } else {
                print("🔗 [HomeView] No profile ID received, clearing active profile")
                self.activeProfileIdForDetail = nil
            }
        }
        // Full-screen cover for the swipeable Recent Plays "story" experience
        .fullScreenCover(item: $followingMusicVM.selectedUser) { profile in
            RecentPlaysStoryView(
                followingMusicVM: followingMusicVM,
                initialProfile: profile
            )
            .environmentObject(authViewModel)
            // Prevent accidental pull-down dismissal while swiping horizontally
            .interactiveDismissDisabled()
        }
        .sheet(isPresented: $showReviewModal) {
            if let song = selectedSongForReview {
                UnifiedReviewView.create(
                    for: song,
                    isPresented: $showReviewModal,
                    onSuccess: {
                        // Refresh the home view after review is added
                        Task {
                            await viewModel.refresh(force: true)
                        }
                    }
                )
            }
        }
        .sheet(isPresented: $showDiscoverySheet) {
            if let toShare = discoveryToShare {
                if toShare.type == "song", let song = toShare.song {
                    ShareDiscoverySheet(song: song) {
                        showDiscoverySheet = false
                        Task { await viewModel.refresh(force: true) }
                    }
                } else if toShare.type == "album", let album = toShare.album {
                    ShareDiscoverySheet(album: album) {
                        showDiscoverySheet = false
                        Task { await viewModel.refresh(force: true) }
                    }
                } else if toShare.type == "artist", let artist = toShare.artist {
                    ShareDiscoverySheet(artist: artist) {
                        showDiscoverySheet = false
                        Task { await viewModel.refresh(force: true) }
                    }
                }
            }
        }
        .sheet(isPresented: $showSongSelectionForReview) {
            ReviewYourMusicView(viewModel: ProfileViewModel.shared)
                .environmentObject(authViewModel)
        }
    }
    
    private var headerSection: some View {
        HStack {
            Text("Snare")
                .font(.system(size: 32, weight: .bold, design: .serif))
                .foregroundColor(.primary)
                .accessibilityLabel("Anthology")
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .background(Color(.systemBackground))
    }
    
    private var content: some View {
        VStack(spacing: 16) {
            // New loading indicator for home feed
            if viewModel.isHomeFeedLoading && viewModel.displayedFollowingActivity.isEmpty {
                VStack {
                    // Use the skeleton for the feed as well
                    ForEach(0..<3) { _ in
                        feedCardSkeleton
                    }
                    Spacer()
                }
            } else {
                // Recently Played Section
                VStack {
                    // Header removed per design request
                    Spacer()
                    
                    if viewModel.isLoading && viewModel.recentlyPlayed.isEmpty {
                        // Silently wait; no spinner to keep UI clean
                        EmptyView()
                    } else if let error = viewModel.error, viewModel.recentlyPlayed.isEmpty {
                        VStack {
                            Text(error)
                            if viewModel.appleMusicAuthStatus != .authorized {
                                Button("Authorize Apple Music") {
                                    MusicPlatformAuthViewModel.shared.connectAppleMusic()
                                }
                            }
                        }
                    } else {
                        // Show a carousel of followed users (including current user)
                        if followingMusicVM.isLoading && followingMusicVM.following.isEmpty {
                            avatarCarouselSkeleton
                        } else if followingMusicVM.following.isEmpty {
                            Text("Follow people to see their recent plays here!")
                                .appTextStyle(.secondary)
                                .foregroundColor(.gray)
                                .padding(.horizontal, 20)
                                .padding(.top, 8)
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 16) {
                                    ForEach(followingMusicVM.following) { user in
                                        Button(action: {
                                            Task {
                                                await followingMusicVM.selectUser(user)
                                            }
                                        }) {
                                            VStack(spacing: 4) {
                                                ProfileAvatar(
                                                    avatarUrl: user.avatar_url, 
                                                    size: 70, 
                                                    showNewMusicIndicator: true,
                                                    userId: user.id
                                                )
                                                Text(user.display_name ?? user.username ?? "Unknown")
                                                    .font(.caption)
                                                    .lineLimit(1)
                                                    .truncationMode(.tail)
                                                    .frame(maxWidth: 70)
                                            }
                                            .frame(width: 70)
                                        }
                                        .buttonStyle(PlainButtonStyle())
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.top, 8)
                            }
                        }
                    }
                }
                
                // Posting indicator (like Instagram)
                if viewModel.isPostingContent {
                    VStack {
                        HStack(spacing: 12) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .blue))
                                .scaleEffect(0.8)
                            
                            Text(viewModel.isPostingReview ? "Posting your review..." : "Sharing your discovery...")
                                .appTextStyle(.body)
                                .foregroundColor(.blue)
                            
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.blue.opacity(0.05))
                                .stroke(Color.blue.opacity(0.2), lineWidth: 1)
                        )
                        .padding(.horizontal, 20)
                    }
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .move(edge: .top)),
                        removal: .opacity.combined(with: .move(edge: .top))
                    ))
                }
                
                // Following Activity Section
                VStack(alignment: .leading, spacing: 16) {
                    if let error = viewModel.error, viewModel.displayedFollowingActivity.isEmpty {
                        Text(error)
                    } else if viewModel.displayedFollowingActivity.isEmpty && !viewModel.isHomeFeedLoading {
                        Text("No activity yet. Follow some people to see what they're listening to!")
                            .appTextStyle(.secondary)
                            .foregroundColor(.gray)
                            .padding(.horizontal, 20)
                    } else {
                        LazyVStack(spacing: 4) {
                            ForEach(viewModel.displayedFollowingActivity) { activity in
                                followingActivityRow(for: activity)
                                    .onAppear {
                                        viewModel.loadMoreFollowingActivityIfNeeded(currentItem: activity)
                                    }
                            }
                            // Footer loader when more content exists
                            if viewModel.displayedFollowingActivity.count < viewModel.followingActivity.count {
                                ProgressView()
                                    .padding()
                            }
                        }
                        .padding(.horizontal, 12)
                    }
                }
            }
        }
    }
    
    private var feedCardSkeleton: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SkeletonView()
                    .frame(width: 40, height: 40)
                    .clipShape(Circle())
                VStack(alignment: .leading) {
                    SkeletonView()
                        .frame(width: 120, height: 16)
                        .cornerRadius(4)
                    SkeletonView()
                        .frame(width: 80, height: 12)
                        .cornerRadius(4)
                }
                Spacer()
            }
            
            SkeletonView()
                .frame(height: 200)
                .cornerRadius(8)
            
            SkeletonView()
                .frame(width: 250, height: 18)
                .cornerRadius(4)
        }
        .padding()
    }

    private var avatarCarouselSkeleton: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(0..<5) { _ in
                    VStack(spacing: 4) {
                        SkeletonView()
                            .frame(width: 70, height: 70)
                            .clipShape(Circle())
                        SkeletonView()
                            .frame(width: 60, height: 12)
                            .cornerRadius(4)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
    }
    
    @ViewBuilder
    private func followingActivityRow(for activity: FeedItem) -> some View {
        switch activity {
        case .listening:
            // No direct UnifiedReviewView for listening activity, fallback or custom view
            EmptyView()
        case .review(let review, let profile):
            FeedReviewCard(
                favorite: review,
                profile: profile,
                onUserTapped: {
                    selectedProfileId = profile.id
                },
                onCardTapped: {
                    // Prefetch comments to speed up detail view (Tip #1)
                    if case .review(let fav, _) = activity {
                        Task.detached {
                            try? await ReviewCommentService.shared.prefetchComments(for: fav.id.uuidString)
                        }
                    }
                    autoFocusComposer = false
                    selectedReviewItem = activity
                },
                onAlbumArtTapped: {
                    handleAlbumArtTap(for: review)
                },
                onCommentTapped: {
                    autoFocusComposer = true
                    selectedReviewItem = activity
                },
                onDelete: {
                    deleteReview(review)
                }
            )
            .buttonStyle(PlainButtonStyle())
        case .discovery(let discovery, let profile):
            FeedDiscoveryCompactCard(
                discovery: discovery,
                profile: profile,
                onUserTapped: { selectedProfileId = profile.id },
                onCardTapped: {
                    // Prefetch discovery comments
                    Task.detached {
                        try? await DiscoveryCommentService.shared.prefetchComments(for: discovery.id.uuidString)
                    }
                    autoFocusComposer = false
                    selectedReviewItem = activity
                },
                onAlbumArtTapped: {
                    handleAlbumArtTap(for: discovery)
                },
                onDelete: {
                    deleteDiscovery(discovery)
                }
            )
        case .repost(let repost):
            VStack(alignment: .leading, spacing: 2) {
                if let reposter = repost.user {
                    RepostHeader(reposter: reposter)
                }
                switch repost.contentType {
                case .review:
                    if let review = repost.content, let origProfile = review.user {
                        FeedReviewCard(
                            favorite: review,
                            profile: origProfile,
                            onUserTapped: { selectedProfileId = origProfile.id },
                            onCardTapped: {
                                // Prefetch comments for reposted review
                                Task.detached {
                                    try? await ReviewCommentService.shared.prefetchComments(for: review.id.uuidString)
                                }
                                autoFocusComposer = false
                                selectedReviewItem = .review(review, origProfile)
                            },
                            onAlbumArtTapped: {
                                handleAlbumArtTap(for: review)
                            },
                            onDelete: {
                                deleteReview(review)
                            }
                        )
                        .buttonStyle(PlainButtonStyle())
                    }
                case .discovery:
                    if let disc = repost.discovery, let origProfile = disc.user {
                        FeedDiscoveryCompactCard(
                            discovery: disc,
                            profile: origProfile,
                            onUserTapped: { selectedProfileId = origProfile.id },
                            onCardTapped: {
                                // Prefetch discovery comments for reposted discovery
                                Task.detached {
                                    try? await DiscoveryCommentService.shared.prefetchComments(for: disc.id.uuidString)
                                }
                                autoFocusComposer = false
                                selectedReviewItem = .discovery(disc, origProfile)
                            },
                            onAlbumArtTapped: {
                                handleAlbumArtTap(for: disc)
                            },
                            onDelete: {
                                deleteDiscovery(disc)
                            }
                        )
                    }
                case .comment:
                    EmptyView()
                }
            }
        }
    }
    
    private func deleteDiscovery(_ discovery: Discovery) {
        print("🐛 [HomeView] deleteDiscovery called for discovery: \(discovery.id)")
        
        // Immediately remove from UI for instant feedback
        NotificationCenter.default.post(name: .discoveryDeleted, object: discovery.id)
        print("🐛 [HomeView] Posted discoveryDeleted notification")
        
        Task {
            do {
                print("🐛 [HomeView] Starting backend deletion")
                try await DiscoveryService.shared.deleteDiscovery(discoveryId: discovery.id)
                print("🐛 [HomeView] Backend deletion successful")
                // No need to refresh since we already removed it from the UI
            } catch {
                print("🐛 [HomeView] Error deleting discovery: \(error)")
                // If deletion fails, refresh to restore the item
                await MainActor.run {
                    Task {
                        await viewModel.refresh(force: true)
                    }
                }
            }
        }
    }
    
    private func deleteReview(_ review: UserFavorite) {
        Task {
            do {
                switch review.itemType {
                case "song":
                    if let song = review.toSong() {
                        try await UnifiedReviewService.shared.deleteReview(for: song)
                    }
                case "album":
                    if let album = review.toAlbum() {
                        try await UnifiedReviewService.shared.deleteReview(for: album)
                    }
                case "artist":
                    if let title = review.title {
                        try await UnifiedReviewService.shared.deleteReview(for: title)
                    }
                default:
                    break
                }
                // Post notification for deletion
                NotificationCenter.default.post(name: .reviewDeleted, object: review.id.uuidString)
                await MainActor.run {
                    // Refresh the feed after deletion
                    Task {
                        await viewModel.refresh(force: true)
                    }
                }
            } catch {
                print("Error deleting review: \(error)")
            }
        }
    }
    
    private func handleAlbumArtTap(for favorite: UserFavorite) {
        switch favorite.itemType {
        case "song":
            if let song = favorite.toSong() {
                selectedSongForDetail = song
            }
        case "album":
            if let album = favorite.toAlbum() {
                selectedAlbumForDetail = album
            }
        case "artist":
            if let artist = favorite.artist {
                selectedArtistForDetail = artist
            }
        default:
            break
        }
    }

    private func handleAlbumArtTap(for discovery: Discovery) {
        switch discovery.itemType {
        case "song":
            if let song = discovery.toSong() {
                selectedSongForDetail = song
            }
        case "album":
            if let albumTitle = discovery.album, let artist = discovery.artist {
                let album = Album(
                    id: UUID(),
                    title: albumTitle,
                    artist: artist,
                    artworkUrl: "",
                    releaseDate: nil,
                    totalTracks: nil,
                    genres: nil,
                    createdAt: Date(),
                    appleMusicId: nil,
                    spotifyId: nil,
                    previewUrl: nil,
                    externalUrls: nil)
                selectedAlbumForDetail = album
            }
        case "artist":
            selectedArtistForDetail = discovery.artist ?? discovery.title ?? ""
        default:
            break
        }
    }
    
    @ViewBuilder
    private func destinationViewForReview(review: UserFavorite, profile: Profile) -> some View {
        let isOwner = viewModel.currentUserID?.uuidString == review.userId
        
        switch review.itemType {
        case "song":
            if let song = review.toSong() {
                MediaDetailView(
                    mediaType: .song(song),
                    isOwner: isOwner,
                    userFavorite: isOwner ? nil : review,
                    onDelete: { /* Handle deletion */ },
                    onUpdate: {
                        Task {
                            await viewModel.loadAllData()
                        }
                    }
                )
            } else {
                // Fallback for invalid song data
                Text("Unable to load song details")
            }
        case "album":
            if let album = review.toAlbum() {
                MediaDetailView(
                    mediaType: .album(album),
                    isOwner: isOwner,
                    userFavorite: isOwner ? nil : review,
                    onDelete: { /* Handle deletion */ },
                    onUpdate: {
                        Task {
                            await viewModel.loadAllData()
                        }
                    }
                )
            } else {
                Text("Unable to load album details")
            }
        case "artist":
            if let artistName = review.artist {
                MediaDetailView(
                    mediaType: .artist(artistName),
                    isOwner: isOwner,
                    userFavorite: isOwner ? nil : review,
                    onDelete: { /* Handle deletion */ },
                    onUpdate: {
                        Task {
                            await viewModel.loadAllData()
                        }
                    }
                )
            } else {
                Text("Unable to load artist details")
            }
        default:
            // Fallback for unknown item types
            Text("Unknown content type")
        }
    }
    
    private var emptyRecentlyPlayedView: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note.list")
                .font(.system(size: 40))
                .foregroundColor(.gray.opacity(0.6))
            
            Text("No recently played music")
                .appTextStyle(.body)
                .foregroundColor(.black)
            
            Text("Play some music on Apple Music or Spotify to see it here.")
                .appTextStyle(.secondary)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .padding(.vertical, 40)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.gray.opacity(0.05))
        )
        .padding(.horizontal, 20)
    }
    
    private var greetingMessage: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 6..<12:
            return "Good Morning!"
        case 12..<18:
            return "Good Afternoon!"
        default:
            return "Good Evening!"
        }
    }
    
    // MARK: - Performance Optimizations
    
    /// Preload critical images for better performance
    private func preloadCriticalImages() {
        // Preload recently played artwork
        let recentlyPlayedUrls = viewModel.recentlyPlayed.compactMap { $0.albumArtUrl }.filter { !$0.isEmpty }
        
        // Preload following activity user avatars
        let avatarUrls = viewModel.displayedFollowingActivity.compactMap { feedItem -> String? in
            switch feedItem {
            case .listening(let history):
                return history.user?.avatar_url
            case .review(_, let profile):
                return profile.avatar_url
            case .discovery(_, let profile):
                return profile.avatar_url
            case .repost(let repost):
                return repost.user?.avatar_url
            }
        }.filter { !$0.isEmpty }
        
        // Preload user avatars from following music
        let followingAvatarUrls = followingMusicVM.following.compactMap { $0.avatar_url }.filter { !$0.isEmpty }
        
        // Batch preload all images
        let allUrls = recentlyPlayedUrls + avatarUrls + followingAvatarUrls
        if !allUrls.isEmpty {
            ImageCacheService.shared.batchPreloadImages(urls: allUrls)
        }
    }
}

struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        HomeView()
    }
} 

struct IdentifiableComment: Identifiable {
    let id: UUID
    let comment: any Codable
    let parent: TwitterCommentRow.ParentType

    init(comment: any Codable, parent: TwitterCommentRow.ParentType) {
        self.comment = comment
        self.parent = parent
        if let c = comment as? ReviewComment {
            self.id = c.id
        } else if let c = comment as? DiscoveryComment {
            self.id = c.id
        } else {
            self.id = UUID() // Fallback, should not happen
        }
    }
}

extension UUID: Identifiable { public var id: UUID { self } } 
