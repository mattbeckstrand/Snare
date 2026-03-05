import SwiftUI

struct ContentView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var deepLinkService: DeepLinkService
    var userProfile: Profile?
    @StateObject private var platformAuthViewModel = MusicPlatformAuthViewModel.shared
    @StateObject private var notificationService = NotificationService.shared
    
    // Navigation state for deep links
    @State private var selectedTab = 0
    @AppStorage("lastSelectedTab") private var lastSelectedTab = 0
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @AppStorage("isFirstLaunchAfterOnboarding") private var isFirstLaunchAfterOnboarding = false
    @State private var showReviewDetail = false
    @State private var showDiscoveryDetail = false
    @State private var showUserProfile = false
    @State private var showComments = false
    @State private var showActivityFeed = false
    @State private var showMessages = false
    @State private var showNotifications = false
    // Data for navigation
    @State private var selectedReview: UserFavorite?
    @State private var selectedDiscovery: Discovery?
    @State private var selectedProfile: Profile?
    @State private var selectedReviewId: String?
    @State private var selectedDiscoveryId: String?
    @State private var selectedUserId: String?
    // Remove selectedProfileId since we're using selectedProfile directly
    
    // Comment navigation state
    @State private var isNavigating = false // Prevent multiple simultaneous navigation attempts
    @State private var pendingReview: UserFavorite? = nil // Store review to present after current view is dismissed
    @State private var pendingDiscovery: Discovery? = nil // Store discovery to present after current view is dismissed
    
    // Error handling alerts
    @State private var showReviewNotFoundAlert = false
    @State private var showDiscoveryNotFoundAlert = false

    // Deep link loading state
    @State private var isDeepLinkLoading = false
    
    @StateObject private var navigationCoordinator = NavigationCoordinator.shared
    @State private var isSheetDismissing = false
    @StateObject private var reelsTabViewModel = MusicReelsViewModel()
    @StateObject private var reelsRouter = SnareRouter()
    @StateObject private var musicPlayer = MusicServiceManager.shared
    @State private var hideNowPlayingBar: Bool = false
    @State private var tabBarHeight: CGFloat = 83
    @State private var hasAppliedInitialTab = false
    
    var body: some View {
        mainTabView
        .safeAreaInset(edge: .bottom) {
            if let song = musicPlayer.currentSong, hideNowPlayingBar == false {
                NowPlayingBar(
                    song: song,
                    isPlaying: musicPlayer.isPlaying,
                    onTogglePlay: {
                        Task { if musicPlayer.isPlaying { _ = try? await musicPlayer.pausePlayback() } else { _ = try? await musicPlayer.resumePlayback() } }
                    },
                    onDismiss: { hideNowPlayingBar = true }
                )
                .padding(.horizontal, 8)
                .padding(.bottom, max(tabBarHeight - 36, 0))
                .transition(.snareToast)
            }
        }
        .environmentObject(platformAuthViewModel)
        .onAppear(perform: handleOnAppear)
        .onDisappear(perform: handleOnDisappear)
        .onChange(of: selectedTab, perform: handleTabChange)
        .onChange(of: musicPlayer.currentSong) { _, _ in hideNowPlayingBar = false }
        .onChange(of: musicPlayer.isPlaying) { _, _ in hideNowPlayingBar = false }
        .onReceive(navigationCoordinator.$currentRequest) { request in
            handleNavigationCoordinatorChange(request)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TabBarHeightDidChange"))) { output in
            if let info = output.userInfo, let h = info["height"] as? CGFloat {
                tabBarHeight = h
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("SwitchToTab")), perform: handleSwitchToTabNotification)
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ShowNotifications")), perform: handleShowNotificationsNotification)
        .onChange(of: showNotifications, perform: handleShowNotificationsChange)
        .fullScreenCover(isPresented: reviewDetailBinding, content: reviewDetailCover)
        .fullScreenCover(isPresented: discoveryDetailBinding, content: discoveryDetailCover)
        .fullScreenCover(isPresented: userProfileBinding, content: userProfileCover)
        .fullScreenCover(isPresented: $deepLinkService.shouldShowPasswordReset, content: passwordResetCover)
        .overlay {
            if isDeepLinkLoading {
                ZStack {
                    Color.black.opacity(0.3)
                        .ignoresSafeArea()
                    ProgressView()
                        .controlSize(.large)
                        .tint(.white)
                }
                .transition(.opacity)
                .animation(.snareStateChange, value: isDeepLinkLoading)
            }
        }
        .alert("Review Not Found", isPresented: $showReviewNotFoundAlert) {
            Button("OK") { }
        } message: {
            Text("The review you're looking for may have been deleted or is no longer available.")
        }
        .alert("Discovery Not Found", isPresented: $showDiscoveryNotFoundAlert) {
            Button("OK") { }
        } message: {
            Text("The discovery you're looking for may have been deleted or is no longer available.")
        }
    }
    
    // MARK: - Computed Properties
    
    private var mainTabView: some View {
        TabView(selection: $selectedTab) {
            // PHASE 2 OPTIMIZATION: Lazy load tab content for better performance
            LazyTabContent(isSelected: selectedTab == 0) {
                HomeView()
            }
            .tabItem { Label("Home", systemImage: "house") }
            .tag(0)
            
            LazyTabContent(isSelected: selectedTab == 1) {
                DiscoverView()
                    .environmentObject(authViewModel)
            }
            .tabItem { Label("Discover", systemImage: "magnifyingglass") }
            .tag(1)
            
            NavigationStack(path: $reelsRouter.path) {
                MusicReelsView(
                    viewModel: reelsTabViewModel,
                    onOpenSong: { song in
                        reelsRouter.push(.songDetail(song))
                    },
                    onOpenArtist: { artistName in
                        reelsRouter.push(.artistDetail(artistName))
                    },
                    onOpenAlbum: { album in
                        reelsRouter.push(.albumDetail(album))
                    }
                )
                .navigationDestination(for: SnareDestination.self) { destination in
                    SnareDestinationResolver(destination: destination)
                        .environmentObject(authViewModel)
                }
            }
                .tabItem { Label("Samples", systemImage: "music.note.list") }
                .tag(2)
            
            LazyTabContent(isSelected: selectedTab == 3) {
                ProfileView(homeViewModel: HomeViewModelFactory.create())
            }
            .tabItem { 
                Label("Profile", systemImage: "person")
            }
            .badge(notificationService.unreadCount > 0 ? notificationService.unreadCount : 0)
            .onChange(of: notificationService.unreadCount) { count in
                // Handle notification count changes
            }
            .tag(3)
        }
        .tint(selectedTab == 2 ? .white : Color.accentColor)
        .animation(.snareStateChange, value: selectedTab)
        // Ensure the TabView's background extends under the tab bar area
        .background(AppColors.background.ignoresSafeArea(edges: .bottom))
        // Inject a UIKit accessor to detect tab reselection events without intercepting touches
        .background(
            Group {
                #if canImport(UIKit)
                TabBarControllerAccessor()
                #else
                EmptyView()
                #endif
            }
        )
        .fullScreenCover(isPresented: $showNotifications) {
            NotificationView()
                .environmentObject(DeepLinkService.shared)
                .presentationBackground(.ultraThinMaterial)
        }
        .onChange(of: showNotifications) { isShowing in
            if !isShowing {
                // When notification view is dismissed, check if we need to navigate
                
                // Check if navigation should happen after dismissal
                if deepLinkService.shouldNavigateAfterDismissal {
                    deepLinkService.shouldNavigateAfterDismissal = false
                    deepLinkService.shouldNavigate = true
                    // Navigation is now handled by NavigationCoordinator, no need to call old handler
                }
                
                // Clear navigation state after navigation coordinator processes the request
                DispatchQueue.main.async {
                    self.deepLinkService.resetAllState()
                }
            }
        }
    }
    
    private var reviewDetailBinding: Binding<Bool> {
        Binding(
            get: { showReviewDetail && selectedReview != nil },
            set: {
                showReviewDetail = $0
                if !$0 {
                    deepLinkService.resetAllState()
                    isNavigating = false
                    selectedReview = nil

                    // Present any pending items on next run loop
                    if let pending = self.pendingReview {
                        self.pendingReview = nil
                        DispatchQueue.main.async {
                            self.selectedReview = pending
                            self.showReviewDetail = true
                        }
                    } else if let pending = self.pendingDiscovery {
                        self.pendingDiscovery = nil
                        DispatchQueue.main.async {
                            self.selectedDiscovery = pending
                            self.showDiscoveryDetail = true
                        }
                    }
                }
            }
        )
    }

    private var discoveryDetailBinding: Binding<Bool> {
        Binding(
            get: { showDiscoveryDetail && selectedDiscovery != nil },
            set: {
                showDiscoveryDetail = $0
                if !$0 {
                    deepLinkService.resetAllState()
                    isNavigating = false
                    selectedDiscovery = nil
                }
            }
        )
    }
    
    private var userProfileBinding: Binding<Bool> {
        Binding(
            get: { showUserProfile && selectedProfile != nil },
            set: { showUserProfile = $0 }
        )
    }
    
    // MARK: - View Builders
    
    @ViewBuilder
    private func reviewDetailCover() -> some View {
        if let review = selectedReview {
            NavigationStack {
                ReviewDetailView(favorite: review, profile: review.user, autoFocus: false, targetCommentId: deepLinkService.targetCommentId)
                    .environmentObject(authViewModel)
                    .onAppear {
                        deepLinkService.resetAllState()
                    }
            }
        }
    }

    @ViewBuilder
    private func discoveryDetailCover() -> some View {
        if let discovery = selectedDiscovery {
            NavigationStack {
                DiscoveryDetailView(
                    discovery: discovery,
                    profile: discovery.user,
                    targetCommentId: deepLinkService.targetCommentId
                )
                .environmentObject(authViewModel)
                .onAppear {
                    deepLinkService.resetAllState()
                }
            }
        }
    }
    
    @ViewBuilder
    private func userProfileCover() -> some View {
        if let profile = selectedProfile {
            UserProfileView(userID: UUID(uuidString: profile.id) ?? UUID(), showCustomNavBar: true)
                .environmentObject(authViewModel)
        }
    }

    @ViewBuilder
    private func passwordResetCover() -> some View {
        if let tokens = deepLinkService.passwordResetTokens,
           let accessToken = tokens["accessToken"],
           let refreshToken = tokens["refreshToken"] {
            SetNewPasswordView(tokens: (accessToken: accessToken, refreshToken: refreshToken))
                .environmentObject(authViewModel)
        }
    }
    
    // MARK: - Event Handlers
    
    private func handleOnAppear() {
        // PHASE 1 OPTIMIZATION: Data loading is now handled by StartupPerformanceManager
        // Only handle tab restoration and first-time user notification permissions here
        
        // PHASE 1 OPTIMIZATION: Restore last tab or default to Home
        if isFirstLaunchAfterOnboarding {
            // First time after onboarding - go to Home tab
            selectedTab = 0 // Home tab
            isFirstLaunchAfterOnboarding = false
            
            // NOTE: Notification permissions are now handled in dedicated onboarding step
        } else {
            // PHASE 1 OPTIMIZATION: Restore last selected tab or default to Home
            let savedTab = UserDefaults.standard.integer(forKey: "lastSelectedTab")
            if savedTab >= 0 && savedTab <= 3 {
                selectedTab = savedTab
            } else {
                // Default to Home tab for fresh installs or invalid saved tab
                selectedTab = 0 // Home tab
            }
        }
        // If the user hasn't completed the Home tutorial yet, ensure we start on Home
        if let userId = authViewModel.user?.id {
            let tutorialKey = "first_review_completed_\(userId)"
            let hasCompletedFirstReview = UserDefaults.standard.bool(forKey: tutorialKey)
            if !hasCompletedFirstReview && selectedTab != 0 {
                print("[ContentView] Tutorial active for user=\(userId). Forcing initial tab to Home.")
                selectedTab = 0
            }
        }
        print("[ContentView] Initial selectedTab=\(selectedTab)")
        
        // Clear any stale deep link state when app appears
        deepLinkService.resetAllState()
        
        // PHASE 1 OPTIMIZATION: Fetch notifications in background
        Task.detached(priority: .background) {
            await notificationService.fetchNotifications()
        }
        
        // Start real-time notification subscription
        notificationService.subscribeToNotifications()

        // Mark initial tab as applied so future tab changes trigger preloading
        hasAppliedInitialTab = true
    }
    
    private func handleOnDisappear() {
        // Unsubscribe from real-time notifications when ContentView disappears
        notificationService.unsubscribeFromNotifications()
    }
    
    private func handleTabChange(_ newTab: Int) {
        // Skip preloading during handleOnAppear's initial tab assignment —
        // HomeView.onAppear handles its own data loading on first appear.
        guard hasAppliedInitialTab else { return }

        // Save the selected tab for next app launch
        lastSelectedTab = newTab
        
        // Pause Reels playback when leaving the Reels tab
        if newTab != 2 {
            reelsTabViewModel.pausePlayback()
        }

        // PHASE 2 OPTIMIZATION: Smart preloading based on tab selection
        Task.detached(priority: .background) {
            switch newTab {
            case 0: // Home tab
                // Preload HomeView cache for instant display
                let _ = await HomeViewCacheManager.shared.getFollowingActivity()
                let _ = await HomeViewCacheManager.shared.getFollowingUsers()
                let _ = await HomeViewCacheManager.shared.getRecentlyPlayed()
            case 1: // Discover tab
                // Preload popular users and suggested users for discover
                await SharedDataManager.shared.getPopularUsers()
                await SharedDataManager.shared.getSuggestedUsers()
            case 2: // Reels tab
                // Preload music reels data if needed
                break
            case 3: // Profile tab
                // Preload user favorites for profile
                await SharedDataManager.shared.getCurrentUserFavorites()
            default:
                break
            }
        }
        
        // Clear deep link state when switching to profile tab to prevent random reviews
        if newTab == 3 { // Profile tab
            // Also clear any stale review/discovery state
            selectedReview = nil
            selectedDiscovery = nil
            showReviewDetail = false
            showDiscoveryDetail = false
            pendingReview = nil
            pendingDiscovery = nil
            
            // Clear any other navigation state that might be set
            selectedReviewId = nil
            selectedDiscoveryId = nil
            selectedUserId = nil
            
            // Post notification to clear any other views that might have review state
            NotificationCenter.default.post(name: NSNotification.Name("ClearReviewState"), object: nil)
        }
    }
    
    private func handleSwitchToTabNotification(_ notification: Notification) {
        if let tabIndex = notification.userInfo?["tabIndex"] as? Int {
            selectedTab = tabIndex
        }
    }
    
    private func handleShowNotificationsNotification(_ notification: Notification) {
        showNotifications = true
    }
    
    private func handleShowNotificationsChange(_ isShowing: Bool) {
        if isShowing {
            // Clear badges immediately when notifications are opened
            notificationService.unreadCount = 0
            PushNotificationService.shared.clearBadge()
        }
    }
    
    private func handleNavigationCoordinatorChange(_ request: NavigationRequest?) {
        guard let request = request else { return }
        // Step 1: Dismiss NotificationView if needed
        if request.requiresSheetDismissal && showNotifications {
            isSheetDismissing = true
            showNotifications = false
            // Next run loop — SwiftUI has committed the dismiss
            DispatchQueue.main.async {
                self.isSheetDismissing = false
                self.handleNavigationCoordinatorChange(request)
            }
            return
        }
        // Step 2: Switch tab if needed
        if let requiredTab = request.requiredTab, selectedTab != requiredTab {
            selectedTab = requiredTab
            // Next run loop — tab switch is committed
            DispatchQueue.main.async {
                self.handleNavigationCoordinatorChange(request)
            }
            return
        }
        // Step 3: Perform navigation
        isDeepLinkLoading = true
        switch request.destination {
        case .profile(let userId):
            Task {
                await loadProfileData(userId: userId.uuidString)
                await MainActor.run { isDeepLinkLoading = false }
            }
        case .review(let reviewId):
            Task {
                await loadReviewData(reviewId: reviewId)
                await MainActor.run { isDeepLinkLoading = false }
            }
        case .discovery(let discoveryId):
            Task {
                await loadDiscoveryData(discoveryId: discoveryId)
                await MainActor.run { isDeepLinkLoading = false }
            }
        case .comment(let commentId):
            Task {
                await loadCommentData(commentId: commentId)
                await MainActor.run { isDeepLinkLoading = false }
            }
        }
        // Step 4: Mark request complete
        navigationCoordinator.markRequestComplete()
    }
    
    // MARK: - Data Loading Functions
    
    private func loadReviewData(reviewId: String) async {
        // Reset state to ensure clean navigation
        await MainActor.run {
            showReviewDetail = false
            showDiscoveryDetail = false
            selectedReview = nil
            selectedDiscovery = nil
        }
        
        // First try to load from reviews table (where reviews are actually stored)
        do {
            let reviews: [UserFavorite] = try await SupabaseService.shared.client.database
                .from("reviews")
                .select("*, user:profiles(*)")
                .eq("id", value: reviewId)
                .execute()
                .value
            
            if let reviewData = reviews.first {
                await MainActor.run {
                    // Double-check that we're not already showing a view to prevent presentation conflicts
                    if !showReviewDetail && !showDiscoveryDetail {
                        // Allow review presentation from any tab
                        selectedReview = reviewData
                        showReviewDetail = true
                    } else {
                        // Store the review to present after the current view is dismissed
                        pendingReview = reviewData
                    }
                }
                return
            }
        } catch {
        }
        
        // If not found in reviews, try discoveries table
        do {
            let discoveries: [Discovery] = try await SupabaseService.shared.client.database
                .from("discoveries")
                .select("*, user:profiles(*)")
                .eq("id", value: reviewId)
                .execute()
                .value
            
            if let discovery = discoveries.first {
                await MainActor.run {
                    selectedDiscovery = discovery
                    showDiscoveryDetail = true
                }
                return
            }
        } catch {
        }
        
        await MainActor.run {
            // Show user feedback that the content couldn't be found
            showReviewNotFoundAlertState()
            // Reset navigation state since we couldn't load the data
            deepLinkService.resetAllState()
            isNavigating = false
        }
    }
    
    private func loadDiscoveryData(discoveryId: String) async {
        // Reset state to ensure clean navigation
        await MainActor.run {
            showReviewDetail = false
            showDiscoveryDetail = false
            selectedReview = nil
            selectedDiscovery = nil
        }
        
        // Load discovery from database
        do {
            let discoveries: [Discovery] = try await SupabaseService.shared.client.database
                .from("discoveries")
                .select("*, user:profiles(*)")
                .eq("id", value: discoveryId)
                .execute()
                .value
            
            if let discovery = discoveries.first {
                await MainActor.run {
                    // Double-check that we're not already showing a view to prevent presentation conflicts
                    if !showReviewDetail && !showDiscoveryDetail {
                        selectedDiscovery = discovery
                        showDiscoveryDetail = true
                    } else {
                        // Store the discovery to present after the current view is dismissed
                        pendingDiscovery = discovery
                    }
                }
                return
            }
        } catch {
            // Handle error silently
        }
        
        await MainActor.run {
            // Show user feedback that the content couldn't be found
            showDiscoveryNotFoundAlertState()
            // Reset navigation state since we couldn't load the data
            deepLinkService.resetAllState()
            isNavigating = false
        }
    }
    
    private func loadProfileData(userId: String) async {
        do {
            let profiles: [Profile] = try await SupabaseService.shared.client.database
                .from("profiles")
                .select("*")
                .eq("id", value: userId)
                .execute()
                .value
            
            if let profile = profiles.first {
                await MainActor.run {
                    print("[DeepLink] loadProfileData fetched profile id=\(profile.id)")
                    selectedProfile = profile
                    showUserProfile = true
                }
            }
        } catch {
            print("[DeepLink][Error] loadProfileData failed for id=\(userId): \(error)")
        }
    }
    
    private func loadCommentData(commentId: String) async {
        // For comment navigation, we need to find the parent content (review or discovery)
        // and then navigate to it with the comment highlighted
        
        do {
            // First try to find the comment in review_comments
            let reviewComments: [ReviewComment] = try await SupabaseService.shared.client.database
                .from("review_comments")
                .select("*, author:profiles(*), review:reviews(*)")
                .eq("id", value: commentId)
                .execute()
                .value
            
            if let comment = reviewComments.first {
                let reviewId = comment.reviewId
                await loadReviewData(reviewId: reviewId)
                await MainActor.run {
                    deepLinkService.targetCommentId = comment.id
                }
                return
            }
            
            // If not found in review_comments, try discovery_comments
            let discoveryComments: [DiscoveryComment] = try await SupabaseService.shared.client.database
                .from("discovery_comments")
                .select("*, author:profiles(*), discovery:discoveries(*)")
                .eq("id", value: commentId)
                .execute()
                .value
            
            if let comment = discoveryComments.first {
                let discoveryId = comment.discoveryId
                await loadDiscoveryData(discoveryId: discoveryId)
                await MainActor.run {
                    deepLinkService.targetCommentId = comment.id
                }
                return
            }
            
        } catch {
            // Handle error silently
        }
        
        // If we can't find the comment, show an error
        await MainActor.run {
            // Could show an alert here
        }
    }
    
    // Comment navigation is now handled through ReviewDetailView and DiscoveryDetailView
    // which show the comments sheet with target comment highlighting
    
    // MARK: - Error Handling Alerts
    
    private func showReviewNotFoundAlertState() {
        showReviewNotFoundAlert = true
    }
    
    private func showDiscoveryNotFoundAlertState() {
        showDiscoveryNotFoundAlert = true
    }
    
}

// MARK: - Now Playing Bar
private struct NowPlayingBar: View {
    let song: Song
    let isPlaying: Bool
    let onTogglePlay: () -> Void
    let onDismiss: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            ArtworkView(item: .song(song))
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            Text(song.title)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundColor(.primary)
            Spacer(minLength: 8)
            Button(action: onTogglePlay) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color.black.opacity(0.8)))
            }
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.secondary)
                    .frame(width: 28, height: 28)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.thinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.15), lineWidth: 0.5)
        )
        .shadow(color: Color.black.opacity(0.15), radius: 6, x: 0, y: 3)
    }
}

#Preview {
    ContentView()
        .environmentObject(AuthViewModel())
        .environmentObject(DeepLinkService.shared)
} 
