import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

struct HomeView: View {
    // Use StateObject to ensure single stable instance of the view model
    @StateObject private var viewModel = HomeViewModelFactory.create()
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var deepLinkService: DeepLinkService
    @State private var scrollOffset: CGFloat = 0
    @State private var selectedProfileId: String? = nil
    @State private var selectedFeedItem: FeedItem? = nil
    @StateObject private var followingMusicVM = FollowingMusicViewModel()
    // Keep cache manager as StateObject since it's a singleton and needs immediate access
    @StateObject private var homeViewCache = HomeViewCacheManager.shared
    // Keep new music service as StateObject since it's a singleton with cached data
    @StateObject private var newMusicService = NewMusicIndicatorService.shared
    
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
    @State private var showDiscoverySheet = false
    @State private var discoveryToShare: (type: String, song: Song?, album: Album?, artist: String?)? = nil
    @State private var showSongSelectionForReview = false
    @State private var showRefreshError = false
    @State private var tutorialPhaseObserver: HomeViewModel.TutorialPhase = .none
    @State private var showMusicReels = false
    @State private var showMessages = false
    @StateObject private var reelsViewModel = MusicReelsViewModel()
    @State private var messagesUnreadCount = 0


    
    @State private var activeProfilePresentedAt: Date? = nil
    // One-time gate to avoid duplicate initial preloads
    @State private var didRunInitialPreload = false
    // Feed toggle: 0 = Following, 1 = For You (default For You for new users)
    @State private var selectedFeedSegment: Int = 1
    #if DEBUG
    @State private var didLogAvatarUsersReady = false
    #endif
    var body: some View {
        homeViewContent
    }

    private var homeViewContent: some View {
        NavigationView {
            ScrollViewReader { proxy in
            ZStack {
                AppColors.background.ignoresSafeArea(edges: .top)
                
                ScrollView {
                    LazyVStack(spacing: 0) {
                        headerSection
                            .id("home_top_anchor")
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
                .onReceive(NotificationCenter.default.publisher(for: .HomeTabReselected)) { _ in
                    withAnimation(.easeInOut(duration: 0.3)) {
                        proxy.scrollTo("home_top_anchor", anchor: .top)
                    }
                }
#if canImport(UIKit)
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                    Task {
                        await viewModel.refreshForYouDelta()
                        // Recompute following users and freeze the avatar order on app foreground
                        _ = await homeViewCache.loadAndSortFollowingUsers(forceRefresh: true)
                        await HomeViewCacheManager.shared.freezeCarouselOrder()
                        await refreshMessagesUnreadCount()
                    }
                }
#endif
                
                // Floating Review Button with Tutorial Hint
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        HStack(alignment: .bottom, spacing: 8) {
                            // Tutorial hint appears to the left of the button when needed
                            if viewModel.tutorialPhase == .plusIntro || tutorialPhaseObserver == .plusIntro {

                                HStack(spacing: 8) {
                                    Button(action: {
                                        print("[Tutorial] Continue tapped on plusIntro")
                                        withAnimation(.easeInOut(duration: 0.15)) {
                                            viewModel.advanceTutorial() // move to switchToForYouIntro
                                        }
                                    }) {
                                        HStack(spacing: 10) {
                                            Text("Tap here to write your first review")
                                                .font(.headline)
                                                .multilineTextAlignment(.center)

                                            Image(systemName: "arrow.right")
                                                .font(.system(size: 18, weight: .bold))
                                        }
                                        .padding(12)
                                        .background(Color.blue)
                                        .foregroundColor(.white)
                                        .cornerRadius(10)
                                        .shadow(color: .black.opacity(0.2), radius: 5, x: 0, y: 2)
                                        .frame(width: 260)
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

                                let phase = viewModel.tutorialPhase
                                print("[Tutorial] Plus tapped. Current phase=\(phase)")
                                if phase == .plusIntro {
                                    // Immediately advance to the For You switching step
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        viewModel.advanceTutorial()
                                    }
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
                if showRefreshError {
                    VStack {
                        Spacer()
                        Text(viewModel.homeFeedError ?? "An unknown error occurred.")
                            .foregroundColor(.white)
                            .padding()
                            .background(Color.black.opacity(0.7))
                            .cornerRadius(10)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                            .padding(.bottom, 50)
                    }
                }
                

            }
            }
            .coordinateSpace(name: "homeOverlay")
            .navigationBarHidden(true)
            .onChange(of: viewModel.homeFeedError) { error in
                if error != nil {
                    showRefreshError = true
                    // Automatically hide after a few seconds
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                        showRefreshError = false
                        viewModel.homeFeedError = nil // Clear the error
                    }
                }
            }
            .onAppear {
                let vm = viewModel
                
                // Load persisted feed preference per-user immediately (synchronous, fast)
                if let userId = authViewModel.user?.id {
                    let key = "home_feed_selection_\(userId)"
                    if let stored = UserDefaults.standard.object(forKey: key) as? Int {
                        self.selectedFeedSegment = stored
                        print("[HomeView] Restored feed selection=\(stored) for user=\(userId)")
                    } else {
                        self.selectedFeedSegment = 1
                        UserDefaults.standard.set(1, forKey: key)
                        print("[HomeView] No stored feed selection. Defaulting to For You for user=\(userId)")
                    }
                }
                
                // During tutorial, ensure we start on Following so the tutorial is visible
                if vm.tutorialPhase != .none {
                    print("[Tutorial] Active phase=\(vm.tutorialPhase). (No longer forcing feed selection.)")
                }
                
                // Initialize tutorial phase observer
                self.tutorialPhaseObserver = vm.tutorialPhase
                
                // All data loading happens in background to avoid blocking UI
                if !didRunInitialPreload {
                    didRunInitialPreload = true
                    Task.detached(priority: .userInitiated) {
                        let __perf_start = CFAbsoluteTimeGetCurrent()
                        // Phase 1: Load cached data in parallel (preserving existing caching behavior)
                        await withTaskGroup(of: Void.self) { group in
                            group.addTask {
                                let _ = await homeViewCache.getFollowingActivity(forceRefresh: false)
                            }
                            group.addTask {
                                let _ = await homeViewCache.getFollowingUsers()
                            }
                            group.addTask {
                                let _ = await homeViewCache.getRecentlyPlayed()
                            }
                            group.addTask {
                                // Update new music indicators (preserving existing functionality)
                                await NewMusicIndicatorService.shared.quickUpdateIndicators()
                            }
                            group.addTask {
                                // Preload For You feed in background (preserving existing preloading)
                                await vm.fetchForYouActivityOptimized()
                            }
                        }
                        #if DEBUG
                        let __perf_ms = (CFAbsoluteTimeGetCurrent() - __perf_start) * 1000
                        print(String(format: "PERF HomeView.onAppear.preload: %.1f ms", __perf_ms))
                        #endif
                        // One-time: freeze the avatar order after initial population
                        await HomeViewCacheManager.shared.freezeCarouselOrder()
                    }
                }
            }
            .onChange(of: selectedFeedSegment) { newVal in
                // Persist selection per-user
                if let userId = authViewModel.user?.id {
                    let key = "home_feed_selection_\(userId)"
                    UserDefaults.standard.set(newVal, forKey: key)
                    print("[HomeView] Feed selection changed to \(newVal == 0 ? "Following" : "For You") for user=\(userId)")
                }
                let vm = viewModel
                if newVal == 1 {
                    // Switched to For You: start auto-delta and ensure freshness
                    vm.startForYouAutoRefreshCycle()
                    Task { await vm.refreshForYouDelta() }
                } else {
                    // Switched away from For You: pause auto-delta
                    _ = vm.pauseForYouAutoRefresh()
                }
                // If we're in the final tutorial step and the user switches to For You, complete tutorial
                if vm.tutorialPhase == .switchToForYouIntro && newVal == 1 {
                    print("[Tutorial] Feed switched to For You during final step (backup). Completing tutorial.")
                    vm.dismissFirstReviewPrompt()
                }
            }
            .onChange(of: newMusicService.hasNewMusicIndicators) { _ in
                // Refresh in place when indicators change; keep existing snapshot visible
                Task {
                    print("[HomeView] Indicators changed; refreshing following users in place")
                    await homeViewCache.loadAndSortFollowingUsers(forceRefresh: true)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .userProfileUpdated)) { _ in
                // Refresh following users when profile is updated
                Task {
                    await homeViewCache.loadAndSortFollowingUsers(forceRefresh: true)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .followingUsersUpdated)) { _ in
                // Force UI refresh when following users are updated
                // The @StateObject should automatically trigger a UI update, but we can force it if needed
                print("[HomeView] NOTIFICATION: followingUsersUpdated received at \(Date())")
            }
            #if DEBUG
            .onChange(of: homeViewCache.cachedFollowingUsers.count) { newCount in
                if newCount > 0 && !didLogAvatarUsersReady {
                    didLogAvatarUsersReady = true
                    print("PERF Avatar users became non-empty: count=\(newCount)")
                }
            }
            #endif
            .onReceive(NotificationCenter.default.publisher(for: .followingActivityUpdated)) { _ in
                print("[HomeView] NOTIFICATION: followingActivityUpdated received at \(Date()) - cache has \(homeViewCache.cachedFollowingActivity.count) items")
                // This notification should trigger UI refresh when background fetch completes
            }
            .onReceive(NotificationCenter.default.publisher(for: .dismissSongSelection)) { _ in
                showSongSelectionForReview = false
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TutorialPhaseChanged"))) { notification in
                if let newPhase = notification.object as? HomeViewModel.TutorialPhase {
                    tutorialPhaseObserver = newPhase
                    print("[HomeView] Tutorial phase observer updated to: \(newPhase)")
                    // Ensure we remain on Following during any active tutorial phase
                    if newPhase != .none && selectedFeedSegment != 0 {
                        print("[Tutorial] Phase=\(newPhase). Forcing feed to Following for visibility.")
                        selectedFeedSegment = 0
                    }
                }
            }
            // Modern navigation handling for profile navigation
            .onChange(of: selectedProfileId) { profileId in
                if let profileId = profileId,
                   let uuid = UUID(uuidString: profileId) {
                    // Navigate to profile using the modern approach
                    activeProfileIdForDetail = uuid
                    // Clear the selectedProfileId after navigation
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        self.selectedProfileId = nil
                    }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())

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
                // Detect early dismissal (presentation conflict) and auto-retry once
                let elapsed = self.activeProfilePresentedAt.map { Date().timeIntervalSince($0) } ?? 999
                if elapsed < 0.5 {
                    print("[DeepLink][Bounce] UserProfileView dismissed after \(String(format: "%.2f", elapsed))s. Retrying presentation...")
                    // Retry presentation after a slightly longer delay to avoid conflicts
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        self.activeProfileIdForDetail = userId
                        self.activeProfilePresentedAt = Date()
                        print("[DeepLink][Bounce] Re-presenting UserProfileView for id=\(userId.uuidString)")
                    }
                    return
                }

                // Normal cleanup when user dismissed intentionally or after stable presentation
                print("[DeepLink] UserProfileView onDisappear, clearing state")
                deepLinkService.resetAllState()
                deepLinkService.isInSheetContext = false

                // Ensure the profile ID is cleared when the view disappears
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    if self.activeProfileIdForDetail == userId {
                        self.activeProfileIdForDetail = nil
                        print("[DeepLink] Cleared activeProfileIdForDetail")
                    }
                }
            }
            .onAppear {
                // Mark that we're in a profile view to prevent conflicts
                print("[DeepLink] Presenting UserProfileView for id=\(userId.uuidString)")
                deepLinkService.isInSheetContext = true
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
                        set: { if !$0 { print("[HomeView] Song detail nav popped; clearing selectedSongForDetail"); selectedSongForDetail = nil } }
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
                        set: { if !$0 { print("[HomeView] Album detail nav popped; clearing selectedAlbumForDetail"); selectedAlbumForDetail = nil } }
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
                        set: { if !$0 { print("[HomeView] Artist detail nav popped; clearing selectedArtistForDetail"); selectedArtistForDetail = nil } }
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

        .onReceive(deepLinkService.$pendingProfileNavigation) { profileId in
            if let profileId = profileId {
                // This handles navigation from within sheets
                // The sheet will be dismissed first, then we'll present the profile
                
                // Use a longer delay to ensure the current sheet is fully dismissed
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    print("[DeepLink] pendingProfileNavigation consumed -> presenting profile id=\(profileId.uuidString)")
                    self.activeProfileIdForDetail = profileId
                    self.activeProfilePresentedAt = Date()
                    // Clear the pending navigation
                    deepLinkService.pendingProfileNavigation = nil
                }
            }
        }
        // Full-screen cover for the swipeable Recent Plays "story" experience
        .fullScreenCover(item: Binding(
            get: { followingMusicVM.selectedUser },
            set: { followingMusicVM.selectedUser = $0 }
        )) { profile in
            let avatarUsers = homeViewCache.presentedFollowingUsers.isEmpty ? homeViewCache.cachedFollowingUsers : homeViewCache.presentedFollowingUsers
            RecentPlaysStoryView(initialProfile: profile, followingUsers: avatarUsers)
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
        // Discovery sheet removed (reviews-only)
        // Handle direct profile navigation requests (e.g., mentions tapped in feed)
        .onReceive(deepLinkService.$activeProfileID) { profileId in
            if let profileId = profileId {
                // Present profile directly when not in a sheet context
                DispatchQueue.main.async {
                    print("[DeepLink] activeProfileID received -> presenting profile id=\(profileId.uuidString)")
                    self.activeProfileIdForDetail = profileId
                    self.activeProfilePresentedAt = Date()
                    // Clear the active profile id to avoid duplicate presentations
                    deepLinkService.activeProfileID = nil
                }
            }
        }
        .sheet(isPresented: $showSongSelectionForReview) {
            ReviewYourMusicView(viewModel: ProfileViewModel.shared)
                .environmentObject(authViewModel)
        }
        .fullScreenCover(isPresented: $showMusicReels) {
            MusicReelsView(viewModel: reelsViewModel)
                .onAppear { print("[HomeView][ReelsCover] onAppear") }
                .onDisappear { print("[HomeView][ReelsCover] onDisappear") }
                .interactiveDismissDisabled()
        }
        .sheet(isPresented: $showMessages) {
            MessagesView()
        }
        .onChange(of: showSongSelectionForReview) { isPresented in
            if !isPresented {
                let phase = viewModel.tutorialPhase
                print("[Tutorial] Review sheet dismissed. Current phase=\(phase)")
            }
        }
        .onAppear {
            Task { await refreshMessagesUnreadCount() }
        }
        .onChange(of: showMessages) { isPresented in
            if !isPresented {
                Task { await refreshMessagesUnreadCount() }
            }
        }
    }
    
    private var headerSection: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Menu {
                    Button(action: { 
                        let vm = viewModel
                        print("[Tutorial] Following button tapped. Current phase: \(vm.tutorialPhase)")
                        if vm.tutorialPhase == .switchToForYouIntro {
                            print("[Tutorial] User tapped Following in Snare menu during final step. Completing tutorial.")
                            vm.dismissFirstReviewPrompt()
                        }
                        selectedFeedSegment = 0
                    }) {
                        Label("Following", systemImage: selectedFeedSegment == 0 ? "checkmark" : "person.2")
                    }
                    
                    
                    Button(action: { 
                        let vm = viewModel
                        print("[Tutorial] For You button tapped. Current phase: \(vm.tutorialPhase)")
                        if vm.tutorialPhase == .switchToForYouIntro {
                            print("[Tutorial] User tapped For You in Snare menu during final step. Completing tutorial.")
                            vm.dismissFirstReviewPrompt()
                        }
                        selectedFeedSegment = 1
                    }) {
                        Label("For You", systemImage: selectedFeedSegment == 1 ? "checkmark" : "star")
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text("Snare")
                            .font(.system(size: 32, weight: .bold, design: .serif))
                            .foregroundColor(.primary)
                            .accessibilityLabel("Anthology")
                        Image(systemName: "chevron.down")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.primary)
                            .offset(y: 2)
                    }
                    .contentShape(Rectangle())
                    .simultaneousGesture(TapGesture().onEnded({
                        let vm = viewModel
                        if vm.tutorialPhase == .switchToForYouIntro {
                            print("[Tutorial] Snare label tapped (menu opening). Completing tutorial.")
                            vm.dismissFirstReviewPrompt()
                        }
                    }))
                }

                Spacer()
                
                // Messages Button
                Button(action: {
                    showMessages = true
                }) {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "paperplane")
                            .font(.title2)
                            .foregroundColor(.primary)
                        if messagesUnreadCount > 0 {
                            Text(messagesUnreadCount > 99 ? "99+" : "\(messagesUnreadCount)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.vertical, 2)
                                .padding(.horizontal, 4)
                                .background(
                                    Capsule().fill(Color.red)
                                )
                                .offset(x: 8, y: -8)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 0)
            .background(AppColors.background)
            
            // Tutorial hint positioned relative to the Snare logo with dismiss X
            if (viewModel.tutorialPhase == .switchToForYouIntro || tutorialPhaseObserver == .switchToForYouIntro) && selectedFeedSegment == 0 {
                HStack(alignment: .center) {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.blue)
                        Text("Tap on 'Snare' to change between For You and Following")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 12)
                            .background(Color.blue)
                            .cornerRadius(10)
                    }
                    .padding(.leading, 20)
                    
                    Button(action: {
                        print("[Tutorial] Final hint X tapped. Completing tutorial.")
                        viewModel.dismissFirstReviewPrompt()
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.blue)
                    }
                    .padding(.leading, 8)
                    
                    Spacer()
                }
                .padding(.top, 8)
                .transition(.opacity)
                .zIndex(10)
            }
        }
    }
    
    @ViewBuilder
    private var content: some View {
        VStack(spacing: 16) {

                                // Show existing content during refresh - less aggressive loading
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
                    
                    // PHASE 3 OPTIMIZATION: Use cached data for instant display
                    if homeViewCache.presentedFollowingUsers.isEmpty && homeViewCache.isFeedLoading && !homeViewCache.hasAnyCachedData {
                        avatarCarouselSkeleton
                    } else if homeViewCache.presentedFollowingUsers.isEmpty {
                        // Show skeleton until the following users list is ready (prevents single-avatar flash)
                        avatarCarouselSkeleton
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 16) {
                                let avatarUsers = homeViewCache.presentedFollowingUsers.isEmpty ? homeViewCache.cachedFollowingUsers : homeViewCache.presentedFollowingUsers
                                ForEach(Array(avatarUsers.enumerated()), id: \.element.id) { index, user in
                                    Button(action: {
                                        // ULTRA-FAST: Preload listening history in background (non-blocking)
                                        Task.detached(priority: .background) {
                                            if let userId = UUID(uuidString: user.id) {
                                                try? await SupabaseService.shared.fetchListeningHistory(userId: userId, limit: 25)
                                            }
                                        }
                                        
                                        // If tapping our own profile, trigger a force resync in background
                                        if let currentUserId = authViewModel.user?.id, currentUserId == user.id {
                                            Task.detached(priority: .background) {
                                                await ProfileViewModel.shared.forceRefreshAll()
                                            }
                                        }
                                        
                                        // Freeze avatar order until manual refresh to prevent flashing due to reordering
                                        Task { await HomeViewCacheManager.shared.freezeCarouselOrder() }
                                        
                                        // ULTRA-FAST: Use cached following users for instant sheet opening
                                        Task { await followingMusicVM.selectUser(user) }
                                    }) {
                                            VStack(spacing: 4) {
                                                                                         carouselAvatar(user: user, index: index)
                                                .onAppear {
                                                    #if DEBUG
                                                    if index == 0 { print("PERF Avatar carousel LazyHStack first render (idx=0)") }
                                                    if index == 7 { print("PERF Avatar carousel first8 rendered (idx=7)") }
                                                    #endif
                                                }
                                                Text(user.display_name ?? user.username ?? "Unknown")
                                                    .font(.caption)
                                                    .lineLimit(1)
                                                    .truncationMode(.tail)
                                                    .frame(maxWidth: 70)
                                                    .foregroundColor(.primary)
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
                        // Prefetch top avatars early (flagged)
                        if PerformanceFeatures.enableAvatarPrefetch {
                            AvatarPrefetcher.shared.prefetchFirst(users: homeViewCache.cachedFollowingUsers, count: 8)
                        }
                        #if DEBUG
                        if !homeViewCache.cachedFollowingUsers.isEmpty {
                            print("PERF Avatar section ready: users=\(homeViewCache.cachedFollowingUsers.count)")
                        }
                        #endif
                        if PerformanceFeatures.staggerFollowingUsersAfterFirstPaint {
                            let delayMs = PerformanceFeatures.followingUsersStaggerMs
                            Task { @MainActor in
                                try? await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
                                _ = await homeViewCache.getFollowingUsers()
                            }
                        }
                        // ULTRA-FAST: Preload listening history for first 3 users in background (non-blocking)
                        Task.detached(priority: .background) {
                            // Capture the users on the main actor before moving to background
                            let usersToPreload = await MainActor.run {
                                return Array(homeViewCache.cachedFollowingUsers.prefix(3))
                            }
                            
                            // Preload in background without blocking UI
                            for user in usersToPreload {
                                if let userId = UUID(uuidString: user.id) {
                                    try? await SupabaseService.shared.fetchListeningHistory(userId: userId, limit: 25)
                                }
                            }
                        }
                    }
                    .onDisappear {
                        // Cancel any remaining avatar prefetches when leaving
                        AvatarPrefetcher.shared.cancelAll()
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
                
                // Removed segmented control; dropdown added in header
                
                // Feed Section (Following or For You)
                VStack(alignment: .leading, spacing: 16) {
                    if selectedFeedSegment == 0 {
                        // FOLLOWING FEED (existing behavior using cached data)
                        if !homeViewCache.cachedFollowingActivity.isEmpty {
                            LazyVStack(spacing: 4) {
                                ForEach(Array(homeViewCache.cachedFollowingActivity.enumerated()), id: \.element.id) { index, activity in
                                    followingActivityRow(for: activity)
                                        .onAppear { 
                                            if index == 0 {
                                                let count = homeViewCache.cachedFollowingActivity.count
                                                let itemId = activity.id
                                                print("[HomeView] UI: Following feed rendered with \(count) items, first item: \(itemId)")
                                            }
                                            viewModel.loadMoreFollowingActivityIfNeeded(currentItem: activity) 
                                        }
                                    // Show tutorial overlays after first review based on phase
                                    if index == 0 {

                                                                                if viewModel.tutorialPhase == .feedIntro || tutorialPhaseObserver == .feedIntro {
                                            FeedIntroOverlay {
                                                withAnimation(.easeInOut(duration: 0.15)) {
                                                    viewModel.advanceTutorial()
                                                }
                                            }
                                            .padding(.vertical, 8)
                                        } else if viewModel.tutorialPhase == .carouselIntro || tutorialPhaseObserver == .carouselIntro {
                                            CarouselIntroOverlay {
                                                withAnimation(.easeInOut(duration: 0.15)) {
                                                    viewModel.advanceTutorial()
                                                }
                                            }
                                            .padding(.vertical, 8)
                                        }
                                    }
                                }
                                if viewModel.displayedFollowingActivity.count < viewModel.followingActivity.count {
                                    ProgressView().padding()
                                }
                            }
                            .padding(.horizontal, 12)
                        } else if homeViewCache.isFeedLoading {
                            VStack(spacing: 8) {
                                if let feedError = homeViewCache.feedError {
                                    HStack(spacing: 8) {
                                        Image(systemName: "wifi.exclamationmark").foregroundColor(.orange)
                                        Text(feedError).appTextStyle(.secondary).foregroundColor(.orange)
                                    }
                                    .padding(.vertical, 8)
                                }
                                ForEach(0..<3) { _ in feedCardSkeleton }
                                Spacer()
                            }
                        } else {


                            if viewModel.tutorialPhase == .feedIntro || tutorialPhaseObserver == .feedIntro {
                                VStack(spacing: 16) {
                                    Text("Your feed is empty for now").appTextStyle(.secondary).foregroundColor(.gray).padding(.horizontal, 20)
                                    FeedIntroOverlay {
                                        withAnimation(.easeInOut(duration: 0.15)) {
                                            viewModel.advanceTutorial()
                                        }
                                    }.padding(.horizontal, 4)
                                }
                            } else if viewModel.tutorialPhase == .carouselIntro || tutorialPhaseObserver == .carouselIntro {
                                VStack(spacing: 16) {
                                    Text("Your feed is empty for now").appTextStyle(.secondary).foregroundColor(.gray).padding(.horizontal, 20)
                                    CarouselIntroOverlay {
                                        withAnimation(.easeInOut(duration: 0.15)) {
                                            viewModel.advanceTutorial()
                                        }
                                    }.padding(.horizontal, 4)
                                }
                            } else {
                                Text("No activity yet. Follow some people to see what they're listening to!")
                                    .appTextStyle(.secondary).foregroundColor(.gray).padding(.horizontal, 20)
                            }
                        }
                    } else {
                        // FOR YOU FEED (global posts excluding reposts)
                        Group {
                            if !viewModel.displayedForYouActivity.isEmpty {
                                LazyVStack(spacing: 4) {
                                    ForEach(Array(viewModel.displayedForYouActivity.enumerated()), id: \.element.id) { _, activity in
                                        followingActivityRow(for: activity)
                                            .onAppear { viewModel.loadMoreForYouActivityIfNeeded(currentItem: activity) }
                                    }
                                    if viewModel.displayedForYouActivity.count < viewModel.forYouActivity.count {
                                        ProgressView().padding()
                                    }
                                }
                                .padding(.horizontal, 12)
                            } else if viewModel.isForYouLoading {
                                VStack(spacing: 8) {
                                    ForEach(0..<3) { _ in feedCardSkeleton }
                                    Spacer()
                                }
                            } else if let err = viewModel.forYouFeedError {
                                HStack(spacing: 8) {
                                    Image(systemName: "wifi.exclamationmark").foregroundColor(.orange)
                                    Text(err).appTextStyle(.secondary).foregroundColor(.orange)
                                }
                                .padding(.horizontal, 20)
                            }
                        }
                        // Prefetch avatars for top authors in For You when list is available
                        .onAppear {
                            if PerformanceFeatures.enableAvatarPrefetch {
                                let authors = viewModel.displayedForYouActivity
                                    .compactMap { $0.user }
                                AvatarPrefetcher.shared.prefetchFirst(users: authors, count: 8)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Messages Unread Count
    private func refreshMessagesUnreadCount() async {
        do {
            let count = try await SupabaseService.shared.fetchTotalUnreadMessages()
            print("[Home][DM] refreshMessagesUnreadCount fetched=\(count)")
            await MainActor.run { messagesUnreadCount = count }
        } catch {
            print("[Home][DM][Error] refreshMessagesUnreadCount failed: \(error)")
            await MainActor.run { messagesUnreadCount = 0 }
        }
    }

    @ViewBuilder
    private func carouselAvatar(user: Profile, index: Int) -> some View {
        #if DEBUG
        ProfileAvatar(
            avatarUrl: user.avatar_url,
            size: 70,
            showNewMusicIndicator: newMusicService.hasNewMusic(for: user.id),
            userId: user.id,
            debugIndex: index
        )
        #else
        ProfileAvatar(
            avatarUrl: user.avatar_url,
            size: 70,
            showNewMusicIndicator: newMusicService.hasNewMusic(for: user.id),
            userId: user.id
        )
        #endif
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
                    print("[HomeView] Card onCardTapped reviewId=\(review.id.uuidString)")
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
                    print("[HomeView] onAlbumArtTapped reviewId=\(review.id.uuidString) type=\(review.itemType)")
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
            switch repost.contentType {
            case .review:
                if let review = repost.content, let origProfile = review.user {
                    FeedReviewCard(
                        favorite: review,
                        profile: origProfile,
                        onUserTapped: { 
                            selectedProfileId = origProfile.id 
                        },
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
                        },
                        reposter: repost.user
                    )
                    .buttonStyle(PlainButtonStyle())
                }
            case .discovery:
                if let disc = repost.discovery, let origProfile = disc.user {
                    FeedDiscoveryCompactCard(
                        discovery: disc,
                        profile: origProfile,
                        onUserTapped: { 
                            selectedProfileId = origProfile.id 
                        },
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
                        },
                        reposter: repost.user
                    )
                }
            case .comment:
                EmptyView()
            }
        }
    }
    
    private func deleteDiscovery(_ discovery: Discovery) {
        
        // Immediately remove from UI for instant feedback (normalize to String)
        NotificationCenter.default.post(name: .discoveryDeleted, object: discovery.id.uuidString)
        
        Task {
            do {
                try await DiscoveryService.shared.deleteDiscovery(discoveryId: discovery.id)
                // No need to refresh since we already removed it from the UI
            } catch {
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
        
        // Immediately remove from UI for instant feedback
        NotificationCenter.default.post(name: .reviewDeleted, object: review.id.uuidString)
        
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
                // No need to refresh since we already removed it from the UI
            } catch {
                // If deletion fails, refresh to restore the item
                await MainActor.run {
                    Task {
                        await viewModel.refresh(force: true)
                    }
                }
            }
        }
    }
    
    private func handleAlbumArtTap(for favorite: UserFavorite) {
        print("[HomeView] handleAlbumArtTap favorite.type=\(favorite.itemType) id=\(favorite.itemId)")
        switch favorite.itemType {
        case "song":
            if let song = favorite.toSong() {
                print("[HomeView] Navigating to Song detail songId=\(song.id.uuidString)")
                selectedSongForDetail = song
            }
        case "album":
            if let album = favorite.toAlbum() {
                print("[HomeView] Navigating to Album detail albumId=\(album.id.uuidString)")
                selectedAlbumForDetail = album
            }
        case "artist":
            if let artist = favorite.artist {
                print("[HomeView] Navigating to Artist detail name=\(artist)")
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
    


            private func performRefresh() async {
        print("[ManualRefresh] start at \(Date())")
        await MainActor.run {
            let presentedTop = homeViewCache.presentedFollowingUsers.prefix(8).map { $0.id.prefix(6) }.joined(separator: ",")
            let cachedTop = homeViewCache.cachedFollowingUsers.prefix(8).map { $0.id.prefix(6) }.joined(separator: ",")
            print("[AvatarOrder][pre] presentedTop=[\(presentedTop)] cachedTop=[\(cachedTop)] frozen=\(!homeViewCache.presentedFollowingUsers.isEmpty)")
        }
        // Run refresh only for the active tab to avoid cross-feed interference
        if selectedFeedSegment == 1 {
            // For You only
            await viewModel.manualForYouRefreshPruneThenDeltaOrFull(maxValidateCount: 20)

            // Always recompute avatar order on manual refresh, even when on For You
            await HomeViewCacheManager.shared.unfreezeCarouselOrder()
            await MainActor.run {
                let presentedTop = homeViewCache.presentedFollowingUsers.prefix(8).map { $0.id.prefix(6) }.joined(separator: ",")
                print("[AvatarOrder][after unfreeze] presentedTop=[\(presentedTop)]")
            }
            // Update indicators first so sorter has fresh ring state
            await NewMusicIndicatorService.shared.updateNewMusicIndicators()
            _ = await homeViewCache.loadAndSortFollowingUsers(forceRefresh: true, bypassDebounce: true)
            await MainActor.run {
                let cachedTop = homeViewCache.cachedFollowingUsers.prefix(8).map { $0.id.prefix(6) }.joined(separator: ",")
                print("[AvatarOrder][post sort] cachedTop=[\(cachedTop)]")
            }
            await HomeViewCacheManager.shared.freezeCarouselOrder()
            #if DEBUG
            HomeViewCacheManager.shared.debugLogCurrentOrders(reason: "performRefresh(ForYou-post-freeze)")
            #endif
        } else {
            // Following only
            // Ensure For You auto-delta is paused during Following manual refresh to prevent -999 cancellations
            let wasRunning = viewModel.pauseForYouAutoRefresh()
            defer { viewModel.resumeForYouAutoRefreshIfNeeded(wasRunning) }
            // Unfreeze carousel order just before recomputing following users
            await HomeViewCacheManager.shared.unfreezeCarouselOrder()
            await homeViewCache.pauseFollowingFetchForPrune()
            await homeViewCache.validateTopFollowingItemsExistence(maxCount: 20)
            await homeViewCache.pruneDeletedFollowingItems(maxCount: 50, source: "manual_refresh")
            // Background following updates
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    let _ = await homeViewCache.getFollowingActivity(forceRefresh: true)
                    await MainActor.run { }
                }
                group.addTask {
                    await homeViewCache.loadAndSortFollowingUsers(forceRefresh: true, bypassDebounce: true)
                }
                group.addTask { await homeViewCache.updateRecentPlaysData() }
                group.addTask { await NewMusicIndicatorService.shared.updateNewMusicIndicators() }
            }
            // After refresh completes, freeze the avatar order and print diagnostic ordering
            await HomeViewCacheManager.shared.freezeCarouselOrder()
            #if DEBUG
            HomeViewCacheManager.shared.debugLogCurrentOrders(reason: "performRefresh(post-freeze)")
            #endif
        }
        await MainActor.run {
            let presentedTop = homeViewCache.presentedFollowingUsers.prefix(8).map { $0.id.prefix(6) }.joined(separator: ",")
            let cachedTop = homeViewCache.cachedFollowingUsers.prefix(8).map { $0.id.prefix(6) }.joined(separator: ",")
            print("[ManualRefresh] done at \(Date()); [AvatarOrder][final] presentedTop=[\(presentedTop)] cachedTop=[\(cachedTop)]")
        }
    }

    private func validateProfileExists(_ profileId: UUID) async -> Bool {
        do {
            let response: [Profile] = try await SupabaseService.shared.client
                .from("profiles")
                .select()
                .eq("id", value: profileId.uuidString)
                .limit(1)
                .execute()
                .value
            
            return !response.isEmpty
        } catch {
            return false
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



extension UUID: Identifiable { public var id: UUID { self } } 
