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
    @State private var showSongDetail = false
    @State private var showAlbumDetail = false
    @State private var showArtistDetail = false
    @State private var showActivityFeed = false
    @State private var showMessages = false
    @State private var showNotifications = false
    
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
    @State private var selectedProfileId: UUID?
    
    // Comment navigation state
    @State private var isNavigating = false // Prevent multiple simultaneous navigation attempts
    @State private var pendingReview: UserFavorite? = nil // Store review to present after current view is dismissed
    @State private var pendingDiscovery: Discovery? = nil // Store discovery to present after current view is dismissed
    
    // Error handling alerts
    @State private var showReviewNotFoundAlert = false
    @State private var showDiscoveryNotFoundAlert = false
    @State private var showReviewLoadErrorAlert = false
    @State private var showDiscoveryLoadErrorAlert = false
    
    var body: some View {
        NavigationStack {
            mainTabView
        }
        .environmentObject(platformAuthViewModel)
        .onAppear(perform: handleOnAppear)
        .onDisappear(perform: handleOnDisappear)
        .onChange(of: selectedTab, perform: handleTabChange)
        .onChange(of: deepLinkService.shouldNavigate, perform: handleDeepLinkNavigationChange)
        .onChange(of: deepLinkService.tappedProfileID, perform: handleTappedProfileIDChange)
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("SwitchToTab")), perform: handleSwitchToTabNotification)
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ShowNotifications")), perform: handleShowNotificationsNotification)
        .onChange(of: showNotifications, perform: handleShowNotificationsChange)
        .fullScreenCover(isPresented: reviewDetailBinding, content: reviewDetailCover)
        .fullScreenCover(isPresented: discoveryDetailBinding, content: discoveryDetailCover)
        .sheet(isPresented: userProfileBinding, content: userProfileSheet)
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
            
            LazyTabContent(isSelected: selectedTab == 2) {
                FriendsView()
            }
            .tabItem { Label("Friends", systemImage: "person.2") }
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
        .overlay(
            // Navigation Links for full-page navigation
            NavigationLink(destination: NotificationView().environmentObject(DeepLinkService.shared), isActive: $showNotifications) {
                EmptyView()
            }
            .hidden()
        )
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
    private func userProfileSheet() -> some View {
        if let profile = selectedProfile {
            UserProfileView(userID: UUID(uuidString: profile.id) ?? UUID())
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
        
        // PHASE 1 OPTIMIZATION: Restore last tab or default to discovery
        if isFirstLaunchAfterOnboarding {
            // First time after onboarding - go to Discovery tab
            selectedTab = 1 // Discovery tab
            isFirstLaunchAfterOnboarding = false
            
            // NOTE: Notification permissions are now handled in dedicated onboarding step
        } else {
            // PHASE 1 OPTIMIZATION: Restore last selected tab or default to discovery
            let savedTab = UserDefaults.standard.integer(forKey: "lastSelectedTab")
            if savedTab >= 0 && savedTab <= 3 {
                selectedTab = savedTab
            } else {
                // Default to discovery tab for fresh installs or invalid saved tab
                selectedTab = 1 // Discovery tab
            }
        }
        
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
            case 2: // Friends tab
                // Preload suggested users for friends
                await SharedDataManager.shared.getSuggestedUsers()
            case 3: // Profile tab
                // Preload user favorites for profile
                await SharedDataManager.shared.getCurrentUserFavorites()
            default:
                break
            }
        }
        
        // Handle profile navigation when switching to home tab
        if newTab == 0 && selectedProfileId != nil {
            // Set the active profile ID in DeepLinkService so HomeView can handle it
            deepLinkService.activeProfileID = selectedProfileId
            deepLinkService.shouldNavigate = true
            // Clear the selected profile ID after setting it
            selectedProfileId = nil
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
    
    private func handleDeepLinkNavigationChange(_ shouldNavigate: Bool) {
        // Allow navigation from any tab, including profile tab
        if shouldNavigate {
            handleDeepLinkNavigation()
        }
    }
    
    private func handleTappedProfileIDChange(_ tappedProfileID: UUID?) {
        if let profileID = tappedProfileID {
            Task {
                await loadProfileData(userId: profileID.uuidString)
            }
        }
    }
    
    private func handleSwitchToTabNotification(_ notification: Notification) {
        print("🟢 ContentView: RECEIVED SwitchToTab notification")
        if let tabIndex = notification.userInfo?["tabIndex"] as? Int {
            print("🟢 ContentView: Switching to tab: \(tabIndex), current tab: \(selectedTab)")
            selectedTab = tabIndex
            print("🟢 ContentView: Tab switched to: \(selectedTab)")
        } else {
            print("🔴 ContentView: No tabIndex in notification userInfo")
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
        // Allow navigation from any tab - notifications should work from anywhere
        
        // Prevent multiple simultaneous navigation attempts
        guard !isNavigating else {
            return
        }
        
        // Additional check: don't start navigation if a view is already showing
        guard !showReviewDetail && !showDiscoveryDetail else {
            return
        }
        
        isNavigating = true
        
        // Handle review navigation
        if let (reviewId, _) = deepLinkService.activeReview {
            selectedReviewId = reviewId
            Task {
                await loadReviewData(reviewId: reviewId)
            }
        }
        
        // Handle discovery navigation
        if let (discoveryId, _) = deepLinkService.activeDiscovery {
            selectedDiscoveryId = discoveryId
            Task {
                await loadDiscoveryData(discoveryId: discoveryId)
            }
        }
        
        // Handle comment navigation
        if let (commentId, parentType) = deepLinkService.activeComment {
            // Allow comment navigation from any tab
            
            // Comment navigation is now handled through review/discovery navigation
            // The comment ID will be passed as targetCommentId to the detail views
        }
        
        // Comment navigation is now handled through review/discovery navigation
        // The comment ID will be passed as targetCommentId to the detail views
        
        // Handle profile navigation
        if let profileId = deepLinkService.activeProfileID {
            selectedProfileId = profileId
            // Switch to the home tab where profile navigation is handled
            selectedTab = 0 // Home tab
            
            // Don't clear navigation state for profile navigation - let HomeView handle it
            // The state will be cleared when the profile view is dismissed
            return
        }
        
        // Clear navigation state after successful navigation for non-profile navigation
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            deepLinkService.resetAllState()
        }
        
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
        
        // Try to load from discoveries table
        do {
            let discoveries: [Discovery] = try await SupabaseService.shared.client.database
                .from("discoveries")
                .select("*, user:profiles(*)")
                .eq("id", value: discoveryId)
                .execute()
                .value
            
            if let discoveryData = discoveries.first {
                await MainActor.run {
                    // Double-check that we're not already showing a view to prevent presentation conflicts
                    if !showReviewDetail && !showDiscoveryDetail {
                        selectedDiscovery = discoveryData
                        showDiscoveryDetail = true
                    } else {
                        // Store the discovery to present after the current view is dismissed
                        pendingDiscovery = discoveryData
                    }
                }
                return
            }
        } catch {
        }
        
        // If not found in discoveries, try reviews table (in case it's actually a review)
        do {
            let reviews: [UserFavorite] = try await SupabaseService.shared.client.database
                .from("reviews")
                .select("*, user:profiles(*)")
                .eq("id", value: discoveryId)
                .execute()
                .value
            
            if let reviewData = reviews.first {
                await MainActor.run {
                    // Allow review presentation from any tab, including profile tab
                    selectedReview = reviewData
                    showReviewDetail = true
                }
                return
            }
        } catch {
        }
        
        await MainActor.run {
            // Show user feedback that the discovery couldn't be found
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
                    selectedProfile = profile
                    showUserProfile = true
                }
            }
        } catch {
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
}

#Preview {
    ContentView()
        .environmentObject(AuthViewModel())
        .environmentObject(DeepLinkService.shared)
} 
