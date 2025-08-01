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
    @StateObject private var homeViewCache = HomeViewCacheManager.shared

    @StateObject private var newMusicService = NewMusicIndicatorService.shared
    
    // Ad====d a state to trigger following list refresh when new music indicators change
    @State private var shouldRefreshFollowing = false

    
    @State private var selectedReviewItem: FeedItem? = nil
    @State private var autoFocusComposer = false
    // Removed to avoid presentation conflicts with ContentView
    // @State private var activeReviewForDetail: UserFavorite? = nil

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
                .background(Color.clear) // Prevent gray overlay during refresh
                .coordinateSpace(name: "scroll")
                .onPreferenceChange(ScrollOffsetPreferenceKey.self) { value in
                    scrollOffset = value
                }
                .refreshable {
                    await performRefresh()
                }
                
                // Floating Review Button with Tutorial Hint
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
HStack(alignment: .bottom, spacing: 8) {
                            // Tutorial hint appears to the left of the button when needed
                            if viewModel.tutorialPhase == .plusIntro {
                                HStack(spacing: 8) {
                                    VStack {
                                        HStack {
                                            Text("Tap here to write your first review")
                                                .font(.headline)
                                                .multilineTextAlignment(.center)
                                            
                                            Button(action: {
                                                viewModel.dismissFirstReviewPrompt()
                                            }) {
                                                Image(systemName: "xmark")
                                                    .font(.system(size: 14, weight: .semibold))
                                                    .foregroundColor(.white.opacity(0.8))
                                            }
                                        }
                                        .padding(12)
                                        .background(Color.blue)
                                        .foregroundColor(.white)
                                        .cornerRadius(10)
                                        .shadow(color: .black.opacity(0.2), radius: 5, x: 0, y: 2)
                                        .frame(width: 220)
                                    }

                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 28, weight: .bold))
                                        .foregroundColor(.blue)
                                        .shadow(color: .black.opacity(0.15), radius: 3, x: 0, y: 2)
                                }
                                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                            }
                            
                            // The plus button (stays in original position)
                            FrostedCircleButton(systemName: "plus") {
                                print("🎵 [HomeView] + button tapped, showing ReviewYourMusicView")
                                if viewModel.tutorialPhase == .plusIntro {
                                    viewModel.advanceTutorial() // later moves to songIntro
                                }
                                showSongSelectionForReview = true
                            }
                            .zIndex(6)
                        }
                        .padding(.trailing, 16)
                        .padding(.bottom, 16)
                    }
                }
                // Tutorial overlays are now integrated into feed content
            }
            .coordinateSpace(name: "homeOverlay")
            .navigationBarHidden(true)
            .onAppear {
                // ULTRA-FAST: Ultra-fast loading using cache manager
                // Load cached data immediately for instant display
                Task {
                    // Load cached feed data (instant)
                    let feedData = await homeViewCache.getFollowingActivity()
                    print("🎯 [HomeView] Loaded feed data on appear: \(feedData.count) items")
                    if !feedData.isEmpty {
                        print("  - First item: \(feedData.first?.id ?? "none")")
                        print("  - Sample items in feed: \(feedData.filter { $0.isSample }.count)")
                    }
                    
                    // Load cached following users (instant)
                    let followingUsers = await homeViewCache.getFollowingUsers()
                    print("🎵 [HomeView] Loaded \(followingUsers.count) following users")
                    
                    // CRITICAL FIX: Force refresh following users to ensure current user is first
                    await homeViewCache.forceRefreshFollowingUsers()
                    
                    // ULTRA-FAST: Aggressive preloading for profile carousel
                    let avatarUrls = followingUsers.compactMap { $0.avatar_url }.filter { !$0.isEmpty }
                    if !avatarUrls.isEmpty {
                        // ULTRA-FAST: Preload all profile images with highest priority
                        for avatarUrl in avatarUrls {
                            ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
                        }
                    }
                    
                    // ULTRA-FAST: Highest priority for current user's avatar
                    if let currentUser = AuthService.shared.session?.user,
                       let currentProfile = followingUsers.first(where: { $0.id.lowercased() == currentUser.id.uuidString.lowercased() }),
                       let avatarUrl = currentProfile.avatar_url, !avatarUrl.isEmpty {
                        ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
                    }
                    
                    // Load cached recently played (instant)
                    let _ = await homeViewCache.getRecentlyPlayed()
                    
                    // ULTRA-FAST: Quick update of new music indicators
                    await NewMusicIndicatorService.shared.quickUpdateIndicators()
                    
                    // ULTRA-FAST: Preload additional profile images from feed
                    await preloadFeedProfileImages()
                }
            }
            .onChange(of: newMusicService.hasNewMusicIndicators) { hasIndicators in
                // Refresh following users when new music indicators change
                print("🎵 [HomeView] New music indicators changed: \(hasIndicators)")
                Task {
                    // Force a complete refresh by invalidating cache and reloading
                    homeViewCache.invalidateFollowingUsersCache()
                    await homeViewCache.loadAndSortFollowingUsers()
                    print("🎵 [HomeView] Following users refreshed after new music indicators change")
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .userProfileUpdated)) { _ in
                // Refresh following users when profile is updated
                print("🎵 [HomeView] Profile updated, refreshing following users")
                Task {
                    await homeViewCache.loadAndSortFollowingUsers(forceRefresh: true)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .followingUsersUpdated)) { _ in
                // Force UI refresh when following users are updated
                print("🎵 [HomeView] Following users updated, refreshing UI")
                // The @StateObject should automatically trigger a UI update, but we can force it if needed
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
                DiscoveryDetailView(discovery: discovery, profile: profile, targetCommentId: nil)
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
                        ReviewDetailView(favorite: review, profile: profile, autoFocus: autoFocusComposer, targetCommentId: nil)
                            .environmentObject(authViewModel)
                    }
                case .discovery(let discovery, let profile):
                    NavigationView {
                        DiscoveryDetailView(discovery: discovery, profile: profile, targetCommentId: nil)
                            .environmentObject(authViewModel)
                    }
                default:
                    EmptyView()
                }
            }
        }
        // Profile navigation only - let ContentView handle review/discovery navigation
        // .fullScreenCover(item: $activeReviewForDetail) { review in
        //     NavigationView {
        //         ReviewDetailView(favorite: review, profile: review.user, targetCommentId: deepLinkService.targetCommentId)
        //         .environmentObject(authViewModel)
        //     }
        // }

        .fullScreenCover(item: $activeProfileIdForDetail) { userId in
            UserProfileView(
                userID: userId, 
                showCustomNavBar: true, 
                sourceTab: 3 // 3 = Profile/Notifications tab
            )
            .environmentObject(authViewModel)
            .onDisappear {
                print("👤 [HomeView] Profile view disappeared, clearing active profile ID")
                // Clear the deep link state when profile view is dismissed
                deepLinkService.resetAllState()
                print("👤 [HomeView] Deep link state cleared after profile view dismissal")
                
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
        // Let ContentView handle review navigation to avoid presentation conflicts
        // .onReceive(deepLinkService.$activeReview) { reviewInfo in
        //     guard let (reviewId, profile) = reviewInfo else { return }
        //     Task {
        //         if let review = await viewModel.fetchReview(byId: reviewId) {
        //             self.activeReviewForDetail = review
        //         }
        //     }
        // }

        .onReceive(deepLinkService.$activeProfileID) { profileId in
            print("🔗 [HomeView] onReceive activeProfileID = \(profileId?.uuidString ?? "nil")")
            if let profileId = profileId {
                // Only set the profile ID if it's a valid UUID and not empty
                if profileId != UUID() {
                    print("🔗 [HomeView] Setting active profile ID: \(profileId)")
                    self.activeProfileIdForDetail = profileId
                    print("🔗 [HomeView] activeProfileIdForDetail set to \(profileId)")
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
            RecentPlaysStoryView(initialProfile: profile)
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

            // PHASE 3 OPTIMIZATION: Show existing content during refresh
            // Only show skeletons if there's truly no data, not during refresh
            if homeViewCache.cachedFollowingActivity.isEmpty && homeViewCache.isFeedLoading && !homeViewCache.hasAnyCachedData {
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
                    
                    // PHASE 3 OPTIMIZATION: Use cached data for instant display
                    if homeViewCache.cachedFollowingUsers.isEmpty && homeViewCache.isFeedLoading && !homeViewCache.hasAnyCachedData {
                        avatarCarouselSkeleton
                    } else if homeViewCache.cachedFollowingUsers.isEmpty {
                        // Show current user as fallback if no following users
                        if let currentUser = AuthService.shared.session?.user {
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 16) {
                                    VStack(spacing: 4) {
                                        ProfileAvatar(
                                            avatarUrl: nil, // Will use default avatar
                                            size: 70, 
                                            showNewMusicIndicator: true,
                                            userId: currentUser.id.uuidString,
                                            isCurrentUser: true
                                        )
                                        Text("You")
                                            .font(.caption)
                                            .lineLimit(1)
                                            .truncationMode(.tail)
                                            .frame(maxWidth: 70)
                                            .foregroundColor(.blue)
                                    }
                                    .frame(width: 70)
                                }
                                .padding(.horizontal, 20)
                                .padding(.top, 8)
                            }
                        } else {
                            Text("Follow people to see their recent plays here!")
                                .appTextStyle(.secondary)
                                .foregroundColor(.gray)
                                .padding(.horizontal, 20)
                                .padding(.top, 8)
                        }
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 16) {
                                ForEach(Array(homeViewCache.cachedFollowingUsers.enumerated()), id: \.element.id) { index, user in
                                    Button(action: {
                                        print("🎵 [HomeView] Button tapped for user: \(user.display_name ?? user.username ?? "Unknown")")
                                        
                                        // Mark this user's profile as viewed to move them to the back
                                        NewMusicIndicatorService.shared.markProfileAsViewed(for: user.id)
                                        
                                        // ULTRA-FAST: Preload listening history immediately for instant sheet opening
                                        Task {
                                            // Preload the user's listening history in background
                                            if let userId = UUID(uuidString: user.id) {
                                                Task.detached {
                                                    try? await SupabaseService.shared.fetchListeningHistory(userId: userId, limit: 25)
                                                }
                                            }
                                        }
                                        
                                        // Refresh the carousel order in background (non-blocking)
                                        Task {
                                            await homeViewCache.loadAndSortFollowingUsers(forceRefresh: true)
                                        }
                                        
                                        // ULTRA-FAST: Use cached following users for instant sheet opening
                                        Task {
                                            // Use existing cached data for immediate response
                                            followingMusicVM.syncSelectedUser(user)
                                            
                                            // Load history in background if not already cached
                                            await followingMusicVM.loadHistory(for: user)
                                        }
                                    }) {
                                            VStack(spacing: 4) {
                                                ProfileAvatar(
                                                    avatarUrl: user.avatar_url, 
                                                    size: 70, 
                                                    showNewMusicIndicator: true,
                                                    userId: user.id,
                                                    isCurrentUser: user.id.lowercased() == AuthService.shared.session?.user.id.uuidString.lowercased()
                                                )
                                                .onAppear {
                                                    // STRATEGIC LOADING: Load visible image immediately, preload next 2 strategically
                                                    if let avatarUrl = user.avatar_url, !avatarUrl.isEmpty {
                                                        print("🔄 [HomeView] Profile carousel item appeared: \(user.display_name ?? user.username ?? "Unknown") at index \(index)")
                                                        ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
                                                        
                                                        // Strategic preloading: Only preload next 2 images to avoid overwhelming
                                                        let nextIndices = [index + 1, index + 2]
                                                        for nextIndex in nextIndices {
                                                            if nextIndex < homeViewCache.cachedFollowingUsers.count {
                                                                let nextUser = homeViewCache.cachedFollowingUsers[nextIndex]
                                                                if let nextAvatarUrl = nextUser.avatar_url, !nextAvatarUrl.isEmpty {
                                                                    // Use medium priority for strategic preloading
                                                                    ImageCacheService.shared.preloadImage(urlString: nextAvatarUrl, priority: .userInitiated)
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                                Text(user.display_name ?? user.username ?? "Unknown")
                                                    .font(.caption)
                                                    .lineLimit(1)
                                                    .truncationMode(.tail)
                                                    .frame(maxWidth: 70)
                                                    .foregroundColor(.black)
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
                    .onAppear {
                        // STRATEGIC LOADING: Load front of carousel first, then strategic preloading
                        let totalUsers = homeViewCache.cachedFollowingUsers.count
                        
                        // Phase 1: Load first 3 visible images with highest priority
                        let initialPreloadCount = min(3, totalUsers)
                        for index in 0..<initialPreloadCount {
                            guard index < homeViewCache.cachedFollowingUsers.count else { break }
                            let user = homeViewCache.cachedFollowingUsers[index]
                            if let avatarUrl = user.avatar_url, !avatarUrl.isEmpty {
                                ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
                            }
                        }
                        
                        // Phase 2: Strategic preloading for next images beyond the first three (medium priority)
                        let strategicPreloadCount = min(8, totalUsers)
                        if strategicPreloadCount > 3 {
                            for index in 3..<strategicPreloadCount {

                            let user = homeViewCache.cachedFollowingUsers[index]
                            if let avatarUrl = user.avatar_url, !avatarUrl.isEmpty {
                                ImageCacheService.shared.preloadImage(urlString: avatarUrl, priority: .userInitiated)

                            }
                        }
                        }
                        
                        // ULTRA-FAST: Preload listening history for first 3 users for instant sheet opening
                        Task.detached {
                            // Capture the users on the main actor before moving to background
                            let usersToPreload = await MainActor.run {
                                return Array(homeViewCache.cachedFollowingUsers.prefix(3))
                            }
                            
                            for user in usersToPreload {
                                if let userId = UUID(uuidString: user.id) {
                                    try? await SupabaseService.shared.fetchListeningHistory(userId: userId, limit: 25)
                                }
                            }
                        }
                        
                        print("🚀 [HomeView] Strategic preloading: \(initialPreloadCount) immediate + \(strategicPreloadCount - 3) strategic = \(strategicPreloadCount) total")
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
                
                // PHASE 3 OPTIMIZATION: Following Activity Section using cached data
                VStack(alignment: .leading, spacing: 16) {
                    // Always show cached content if it exists, even during refresh
                    if !homeViewCache.cachedFollowingActivity.isEmpty {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(homeViewCache.cachedFollowingActivity.enumerated()), id: \.element.id) { index, activity in
                                followingActivityRow(for: activity)
                                    .onAppear {
                                        viewModel.loadMoreFollowingActivityIfNeeded(currentItem: activity)
                                    }
                                
                                // Show tutorial overlays after first review based on phase
                                if index == 0 {
                                    if viewModel.tutorialPhase == .feedIntro {
                                        FeedIntroOverlay {
                                            viewModel.advanceTutorial()
                                        }
                                        .padding(.vertical, 8)
                                    } else if viewModel.tutorialPhase == .carouselIntro {
                                        CarouselIntroOverlay {
                                            viewModel.advanceTutorial()
                                        }
                                        .padding(.vertical, 8)
                                    }
                                }
                            }
                            // Footer loader when more content exists
                            if viewModel.displayedFollowingActivity.count < viewModel.followingActivity.count {
                                ProgressView()
                                    .padding()
                            }
                        }
                        .padding(.horizontal, 12)
                    } else if homeViewCache.isFeedLoading {
                        // Show skeleton only if loading and no cached data
                        VStack {
                            ForEach(0..<3) { _ in
                                feedCardSkeleton
                            }
                            Spacer()
                        }
                    } else {
                        // Show tutorial overlays based on phase, otherwise show empty state
                        if viewModel.tutorialPhase == .feedIntro {
                            VStack(spacing: 16) {
                                Text("Your feed is empty for now")
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.gray)
                                    .padding(.horizontal, 20)
                                
                                FeedIntroOverlay {
                                    viewModel.advanceTutorial()
                                }
                                .padding(.horizontal, 4)
                            }
                        } else if viewModel.tutorialPhase == .carouselIntro {
                            VStack(spacing: 16) {
                                Text("Your feed is empty for now")
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.gray)
                                    .padding(.horizontal, 20)
                                
                                CarouselIntroOverlay {
                                    viewModel.advanceTutorial()
                                }
                                .padding(.horizontal, 4)
                            }
                        } else {
                            // Show empty state only if not loading and no cached data
                            Text("No activity yet. Follow some people to see what they're listening to!")
                                .appTextStyle(.secondary)
                                .foregroundColor(.gray)
                                .padding(.horizontal, 20)
                        }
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
    
    /// ULTRA-FAST: Preload critical images for better performance
    private func preloadCriticalImages() {
        // ULTRA-FAST: Use dedicated profile image preloader for feed items
        let feedItems = homeViewCache.cachedFollowingActivity
        ProfileImagePreloader.shared.preloadFeedProfileImages(feedItems: feedItems)
        
        // ULTRA-FAST: Preload recently played artwork
        let recentlyPlayedUrls = homeViewCache.cachedRecentlyPlayed.compactMap { $0.albumArtUrl }.filter { !$0.isEmpty }
        
        // ULTRA-FAST: Preload other images normally
        if !recentlyPlayedUrls.isEmpty {
            ImageCacheService.shared.batchPreloadImages(urls: recentlyPlayedUrls)
        }
    }

    private func performRefresh() async {
        print("🔄 [HomeView] Performing refresh...")
        
        // PHASE 3 OPTIMIZATION: Background refresh that keeps content visible
        // Don't invalidate caches immediately - keep existing content visible
        // Instead, load fresh data in background and update when ready
        
        // Always trigger a lightweight background sync first
        await SyncManager.shared.quickSync()
        
        // Load fresh data in parallel without clearing existing cache
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                // Load fresh following activity without invalidating cache first
                let _ = await homeViewCache.getFollowingActivity(forceRefresh: true)
            }
            group.addTask {
                // Refresh following users in background without clearing cache first
                await homeViewCache.loadAndSortFollowingUsers(forceRefresh: true)
            }
            group.addTask {
                // CENTRALIZED: Use single method to update recent plays
                await homeViewCache.updateRecentPlaysData()
            }
            group.addTask {
                await NewMusicIndicatorService.shared.updateNewMusicIndicators()
            }
        }
        
        // Preload images for the newly loaded data so avatars show immediately
        await MainActor.run {
            preloadCriticalImages()
        }
        print("🔄 [HomeView] Refresh complete - content updated in background.")
    }

    private func preloadFeedProfileImages() async {
        // ULTRA-FAST: Use dedicated profile image preloader for feed items
        let feedItems = homeViewCache.cachedFollowingActivity
        ProfileImagePreloader.shared.preloadFeedProfileImages(feedItems: feedItems)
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



extension UUID: Identifiable { public var id: UUID { self } } 

