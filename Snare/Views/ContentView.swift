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
    @State private var showOnboardingFlow = false
    @State private var showReviewDetail = false
    @State private var showDiscoveryDetail = false
    @State private var showUserProfile = false
    @State private var showComments = false
    @State private var showSongDetail = false
    @State private var showAlbumDetail = false
    @State private var showArtistDetail = false
    @State private var showActivityFeed = false
    @State private var showMessages = false
    @State private var showNotifications = false
    @State private var messagesUnreadCount = 0
    
    // Data for navigation
    @State private var selectedReview: UserFavorite?
    @State private var selectedDiscovery: Discovery?
    @State private var selectedProfile: Profile?
    @State private var selectedSong: Song?
    @State private var selectedAlbum: Album?
    @State private var selectedArtist: String?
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
    @State private var showReviewLoadErrorAlert = false
    @State private var showDiscoveryLoadErrorAlert = false
    
    @StateObject private var navigationCoordinator = NavigationCoordinator.shared
    @State private var isSheetDismissing = false
    @StateObject private var reelsTabViewModel = MusicReelsViewModel()
    @StateObject private var musicPlayer = MusicServiceManager.shared
    @State private var hideNowPlayingBar: Bool = false
    @State private var tabBarHeight: CGFloat = 83
    
    // Computed property to check if user needs onboarding based on server state
    private var needsOnboarding: Bool {
        // Allow onboarding checks during signup flow when we have a valid session but isAuthenticated is still false
        guard authViewModel.isAuthenticated || authViewModel.authState != .signedOut else { 
            print("[ContentView] needsOnboarding: not authenticated and signed out, returning false")
            return false 
        }
        
        if !authViewModel.isAuthenticated && authViewModel.authState != .signedOut {
            print("[ContentView] needsOnboarding: using fallback - not fully authenticated but have valid session (authState: \(authViewModel.authState))")
        }
        
        let serverCompleted = authViewModel.user?.onboarding_completed
        let localCompleted = hasCompletedOnboarding
        
        let result: Bool
        if let serverCompleted = serverCompleted {
            result = !serverCompleted
            print("[ContentView] needsOnboarding: using server state - serverCompleted: \(serverCompleted), result: \(result)")
        } else {
            result = !localCompleted
            print("[ContentView] needsOnboarding: server state nil, using local - localCompleted: \(localCompleted), result: \(result)")
            print("[ContentView] needsOnboarding: authViewModel.user is \(authViewModel.user == nil ? "nil" : "loaded"), authState: \(authViewModel.authState)")
        }
        
        return result
    }
    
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
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .environmentObject(platformAuthViewModel)
        .onAppear(perform: handleOnAppear)
        .onDisappear(perform: handleOnDisappear)
        .task { await refreshMessagesUnreadBadge() }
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
        .onReceive(NotificationCenter.default.publisher(for: .onboardingCompleted)) { _ in
            hasCompletedOnboarding = true
            showOnboardingFlow = false
            // Navigate to For You (Home) tab
            selectedTab = 0
        }
        .onChange(of: showNotifications, perform: handleShowNotificationsChange)
        .onChange(of: showSongDetail) { _, isShowing in print("[ContentView][NavDiag] showSongDetail = \(isShowing)") }
        .onChange(of: showAlbumDetail) { _, isShowing in print("[ContentView][NavDiag] showAlbumDetail = \(isShowing)") }
        .onChange(of: showArtistDetail) { _, isShowing in print("[ContentView][NavDiag] showArtistDetail = \(isShowing)") }
        .fullScreenCover(isPresented: $showSongDetail, onDismiss: { print("[ContentView][NavDiag] song cover dismissed"); selectedSong = nil }) {
            songDetailCover()
        }
        .fullScreenCover(isPresented: $showAlbumDetail, onDismiss: { print("[ContentView][NavDiag] album cover dismissed"); selectedAlbum = nil }) {
            albumDetailCover()
        }
        .fullScreenCover(isPresented: $showArtistDetail, onDismiss: { print("[ContentView][NavDiag] artist cover dismissed"); selectedArtist = nil }) {
            artistDetailCover()
        }
        .fullScreenCover(isPresented: reviewDetailBinding, content: reviewDetailCover)
        .fullScreenCover(isPresented: discoveryDetailBinding, content: discoveryDetailCover)
        .fullScreenCover(isPresented: userProfileBinding, content: userProfileCover)
        .fullScreenCover(isPresented: $deepLinkService.shouldShowPasswordReset, content: passwordResetCover)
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
        .alert("Error Loading Review", isPresented: $showReviewLoadErrorAlert) {
            Button("OK") { }
        } message: {
            Text("There was an error loading the review. Please try again.")
        }
        .alert("Error Loading Discovery", isPresented: $showDiscoveryLoadErrorAlert) {
            Button("OK") { }
        } message: {
            Text("There was an error loading the discovery. Please try again.")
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
            
            MusicReelsView(
                viewModel: reelsTabViewModel,
                onOpenSong: { song in
                    print("[ContentView][NavDiag] onOpenSong received -> \(song.title)")
                    selectedSong = song
                    showSongDetail = true
                },
                onOpenArtist: { artistName in
                    print("[ContentView][NavDiag] onOpenArtist received -> \(artistName)")
                    selectedArtist = artistName
                    showArtistDetail = true
                },
                onOpenAlbum: { album in
                    print("[ContentView][NavDiag] onOpenAlbum received -> \(album.title)")
                    selectedAlbum = album
                    showAlbumDetail = true
                }
            )
                .onAppear { print("[ContentView][SamplesTab] onAppear") }
                .onDisappear { print("[ContentView][SamplesTab] onDisappear") }
                .tabItem { Label("Samples", systemImage: "music.note.list") }
                .tag(2)
            
            LazyTabContent(isSelected: selectedTab == 3) {
                ChatView(isOnboarding: false)
            }
            .tabItem { Label("Assistant", systemImage: "message") }
            .tag(3)
            
            LazyTabContent(isSelected: selectedTab == 4) {
                ProfileView(homeViewModel: HomeViewModelFactory.create())
            }
            .tabItem { 
                Label("Profile", systemImage: "person")
            }
            .badge(notificationService.unreadCount > 0 ? notificationService.unreadCount : 0)
            .onChange(of: notificationService.unreadCount) { count in
                // Handle notification count changes
            }
            .tag(4)
        }
        .tint(selectedTab == 2 ? .white : Color.accentColor)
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
            NotificationView().environmentObject(DeepLinkService.shared)
        }
        .fullScreenCover(isPresented: $showOnboardingFlow) {
            OnboardingFlowView()
                .environmentObject(authViewModel)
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
                
                // Clear navigation state after a delay to allow navigation to complete
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    deepLinkService.resetAllState()
                }
            }
        }
    }
    
    private var reviewDetailBinding: Binding<Bool> {
        Binding(
            get: { 
                // Allow review detail presentation from any tab
                let shouldShow = showReviewDetail && selectedReview != nil
                return shouldShow
            },
            set: { 
                showReviewDetail = $0
                if !$0 {
                    // Immediately clear deep link state to prevent persistence
                    deepLinkService.resetAllState()
                    isNavigating = false
                    
                    // Clear navigation state when user manually dismisses the view
                    // Add a longer delay to ensure the view is fully dismissed before clearing state
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        // Double-check that state is cleared
                        deepLinkService.resetAllState()
                        isNavigating = false
                        
                        // Check if there are pending items to present
                        if let pendingReview = self.pendingReview {
                            self.selectedReview = pendingReview
                            self.showReviewDetail = true
                            self.pendingReview = nil
                        } else if let pendingDiscovery = self.pendingDiscovery {
                            self.selectedDiscovery = pendingDiscovery
                            self.showDiscoveryDetail = true
                            self.pendingDiscovery = nil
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
                    // Immediately clear deep link state to prevent persistence
                    deepLinkService.resetAllState()
                    isNavigating = false
                    
                    // Clear navigation state when user manually dismisses the view
                    // Add a small delay to ensure the view is fully dismissed before clearing state
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        // Double-check that state is cleared
                        deepLinkService.resetAllState()
                        isNavigating = false
                    }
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
            NavigationView {
                ReviewDetailView(favorite: review, profile: review.user, autoFocus: false, targetCommentId: deepLinkService.targetCommentId)
                    .environmentObject(authViewModel)
                    .onAppear {
                        // Clear deep link state when view appears to prevent persistence
                        deepLinkService.resetAllState()
                    }
                    .onDisappear {
                    }
            }
        }
    }
    
    @ViewBuilder
    private func discoveryDetailCover() -> some View {
        if let discovery = selectedDiscovery {
            NavigationView {
                DiscoveryDetailView(
                    discovery: discovery, 
                    profile: discovery.user,
                    targetCommentId: deepLinkService.targetCommentId
                )
                .environmentObject(authViewModel)
                .onAppear {
                    // Clear any stale deep link state when view appears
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
    private func songDetailCover() -> some View {
        if let song = selectedSong {
            NavigationView {
                NewSongDetailView(song: song)
                    .environmentObject(authViewModel)
                    .toolbar(.visible, for: .navigationBar)
                    .background(AppColors.background.ignoresSafeArea())
            }
        }
    }

    @ViewBuilder
    private func albumDetailCover() -> some View {
        if let album = selectedAlbum {
            NavigationView {
                AlbumDetailView(album: album)
                    .environmentObject(authViewModel)
                    .toolbar(.visible, for: .navigationBar)
                    .background(AppColors.background.ignoresSafeArea())
            }
        }
    }

    @ViewBuilder
    private func artistDetailCover() -> some View {
        if let artist = selectedArtist {
            NavigationView {
                ArtistDetailView(artistName: artist)
                    .environmentObject(authViewModel)
                    .toolbar(.visible, for: .navigationBar)
                    .background(AppColors.background.ignoresSafeArea())
            }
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
        print("[ContentView] handleOnAppear called - isAuthenticated: \(authViewModel.isAuthenticated), authState: \(authViewModel.authState)")
        print("[ContentView] handleOnAppear - user profile loaded: \(authViewModel.user != nil), onboarding_completed: \(authViewModel.user?.onboarding_completed?.description ?? "nil")")
        
        // Check if user needs onboarding based on server state
        let onboardingNeeded = needsOnboarding
        print("[ContentView] handleOnAppear - needsOnboarding result: \(onboardingNeeded)")
        
        if onboardingNeeded {
            print("[ContentView] User needs onboarding - server completed: \(authViewModel.user?.onboarding_completed?.description ?? "nil"), local completed: \(hasCompletedOnboarding)")
            // Delay onboarding slightly to ensure UI is ready
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                print("[ContentView] Showing onboarding flow after delay")
                showOnboardingFlow = true
            }
            return
        } else {
            print("[ContentView] User does not need onboarding, proceeding to main app")
        }
        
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
            if savedTab >= 0 && savedTab <= 4 {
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
    }
    
    private func handleOnDisappear() {
        // Unsubscribe from real-time notifications when ContentView disappears
        notificationService.unsubscribeFromNotifications()
    }
    
    private func handleTabChange(_ newTab: Int) {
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
                // Preload popular users for discover
                await SharedDataManager.shared.getPopularUsers()
            case 2: // Reels tab
                // Preload music reels data if needed
                break
            case 3: // Friends tab
                // Preload suggested users for friends
                await SharedDataManager.shared.getSuggestedUsers()
            case 4: // Profile tab
                // Preload user favorites for profile
                await SharedDataManager.shared.getCurrentUserFavorites()
            default:
                break
            }
        }
        
        // Clear deep link state when switching to profile tab to prevent random reviews
        if newTab == 4 { // Profile tab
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
    
    // MARK: - Deep Link Navigation Handler
    private func handleDeepLinkNavigation() {
        // This method is now deprecated - all navigation is handled by NavigationCoordinator
        // Keep for legacy support but don't add new logic here
    }
    
    private func handleNavigationCoordinatorChange(_ request: NavigationRequest?) {
        guard let request = request else { return }
        // Step 1: Dismiss NotificationView if needed
        if request.requiresSheetDismissal && showNotifications {
            isSheetDismissing = true
            showNotifications = false
            // Wait for sheet to be dismissed before proceeding
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                isSheetDismissing = false
                handleNavigationCoordinatorChange(request)
            }
            return
        }
        // Step 2: Switch tab if needed
        if let requiredTab = request.requiredTab, selectedTab != requiredTab {
            selectedTab = requiredTab
            // Wait for tab switch to complete
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                handleNavigationCoordinatorChange(request)
            }
            return
        }
        // Step 3: Perform navigation
        switch request.destination {
        case .profile(let userId):
            Task {
                await loadProfileData(userId: userId.uuidString)
            }
        case .review(let reviewId):
            Task { await loadReviewData(reviewId: reviewId) }
        case .discovery(let discoveryId):
            Task { await loadDiscoveryData(discoveryId: discoveryId) }
        case .comment(let commentId):
            Task { await loadCommentData(commentId: commentId) }
        }
        // Step 4: Mark request complete
        navigationCoordinator.markRequestComplete()
    }
    
    // MARK: - Data Loading Functions
    
        private func loadReviewData(reviewId: String) async {
        
        // Always reset state to ensure clean navigation
        await MainActor.run {
            // Dismiss any existing presentations first
            if showReviewDetail || showDiscoveryDetail {
                showReviewDetail = false
                showDiscoveryDetail = false
                // Add a longer delay to ensure dismissal completes
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    self.selectedReview = nil
                    self.selectedDiscovery = nil
                }
            } else {
                selectedReview = nil
                selectedDiscovery = nil
            }
        }
        
        // Wait a bit longer if we had to dismiss existing presentations
        if showReviewDetail || showDiscoveryDetail {
            try? await Task.sleep(nanoseconds: 400_000_000) // 0.4 seconds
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
        // Always reset state to ensure clean navigation
        await MainActor.run {
            // Dismiss any existing presentations first
            if showReviewDetail || showDiscoveryDetail {
                showReviewDetail = false
                showDiscoveryDetail = false
                // Add a longer delay to ensure dismissal completes
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    self.selectedReview = nil
                    self.selectedDiscovery = nil
                }
            } else {
                selectedReview = nil
                selectedDiscovery = nil
            }
        }
        
        // Wait a bit longer if we had to dismiss existing presentations
        if showReviewDetail || showDiscoveryDetail {
            try? await Task.sleep(nanoseconds: 400_000_000) // 0.4 seconds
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
    
    private func showReviewLoadErrorAlertState() {
        showReviewLoadErrorAlert = true
    }
    
    private func showDiscoveryLoadErrorAlertState() {
        showDiscoveryLoadErrorAlert = true
    }

    private func refreshMessagesUnreadBadge() async {
        do {
            let count = try await SupabaseService.shared.fetchTotalUnreadMessages()
            await MainActor.run { messagesUnreadCount = count }
        } catch {
            await MainActor.run { messagesUnreadCount = 0 }
        }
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
