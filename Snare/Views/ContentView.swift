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
    @State private var targetCommentId: UUID?
    @State private var isNavigating = false // Prevent multiple simultaneous navigation attempts
    
    var body: some View {
        NavigationStack {
            TabView(selection: $selectedTab) {
                HomeView()
                    .tabItem { Label("Home", systemImage: "house") }
                    .tag(0)
                DiscoverView()
                    .environmentObject(authViewModel)
                    .tabItem { Label("Discover", systemImage: "magnifyingglass") }
                    .tag(1)
                FriendsView()
                    .tabItem { Label("Friends", systemImage: "person.2") }
                    .tag(2)
                // Use original ProfileView for current user
                ProfileView(homeViewModel: HomeViewModelFactory.create())
                .tabItem { 
                    Label("Profile", systemImage: "person")
                }
                .badge(notificationService.unreadCount > 0 ? notificationService.unreadCount : 0)
                .tag(3)
            }
        }
        .environmentObject(platformAuthViewModel)
        .onAppear {
            // Set initial tab based on onboarding status
            if isFirstLaunchAfterOnboarding {
                // First time after onboarding - go to Discovery tab
                selectedTab = 1 // Discovery tab
                isFirstLaunchAfterOnboarding = false
                print("🎯 [ContentView] First time user - navigating to Discovery tab")
                
                // Request notification permissions for first-time users
                Task {
                    // Small delay to ensure the UI is fully loaded
                    try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
                    print("🔔 [ContentView] Requesting notification permissions for first-time user")
                    let granted = await PushNotificationService.shared.requestFullAuthorization()
                    if granted {
                        print("✅ [ContentView] Notification permissions granted for first-time user")
                    } else {
                        print("❌ [ContentView] Notification permissions not granted for first-time user")
                    }
                }
            } else {
                // Returning user - restore last selected tab
                selectedTab = lastSelectedTab
                print("🎯 [ContentView] Returning user - restoring to tab: \(lastSelectedTab)")
            }
            
            // Fetch notifications for badge count
            Task {
                await notificationService.fetchNotifications()
            }
        }
        .onChange(of: selectedTab) { newTab in
            // Save the selected tab for next app launch
            lastSelectedTab = newTab
            print("🎯 [ContentView] Tab changed to: \(newTab)")
        }
        // Handle deep link navigation
        .onChange(of: deepLinkService.shouldNavigate) { shouldNavigate in
            if shouldNavigate {
                handleDeepLinkNavigation()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("SwitchToTab"))) { notification in
            if let tabIndex = notification.userInfo?["tabIndex"] as? Int {
                print("🎯 [ContentView] Received notification to switch to tab: \(tabIndex)")
                selectedTab = tabIndex
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .dismissAllSheets)) { _ in
            print("🔗 [ContentView] Dismissing all sheets for deep link navigation")
            showReviewDetail = false
            showDiscoveryDetail = false
            showUserProfile = false
        }
        // Navigation sheets for deep links - only show when data is available
        .sheet(isPresented: Binding(
            get: { showReviewDetail && selectedReview != nil },
            set: { showReviewDetail = $0 }
        )) {
            if let review = selectedReview {
                ReviewDetailView(
                    favorite: review, 
                    profile: review.user,
                    targetCommentId: targetCommentId
                )
            }
        }
        .sheet(isPresented: Binding(
            get: { showDiscoveryDetail && selectedDiscovery != nil },
            set: { showDiscoveryDetail = $0 }
        )) {
            if let discovery = selectedDiscovery {
                DiscoveryDetailView(
                    discovery: discovery, 
                    profile: discovery.user,
                    targetCommentId: targetCommentId
                )
            }
        }
        .sheet(isPresented: Binding(
            get: { showUserProfile && selectedProfile != nil },
            set: { showUserProfile = $0 }
        )) {
            if let profile = selectedProfile {
                UserProfileView(userID: UUID(uuidString: profile.id) ?? UUID())
            }
        }
        // Comment navigation is now handled through ReviewDetailView and DiscoveryDetailView
        // which show the comments sheet with target comment highlighting
        // Error handling alerts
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
    
    // MARK: - Deep Link Navigation Handler
    private func handleDeepLinkNavigation() {
        // Prevent multiple simultaneous navigation attempts
        guard !isNavigating else {
            print("🔗 [ContentView] Navigation already in progress, skipping")
            return
        }
        
        isNavigating = true
        
        print("🔗 [ContentView] Handling deep link navigation")
        print("🔗 [ContentView] Active review: \(deepLinkService.activeReview?.0 ?? "nil")")
        print("🔗 [ContentView] Active discovery: \(deepLinkService.activeDiscovery?.0 ?? "nil")")
        print("🔗 [ContentView] Active comment: \(deepLinkService.activeComment?.0 ?? "nil")")
        print("🔗 [ContentView] Active profile ID: \(deepLinkService.activeProfileID?.uuidString ?? "nil")")
        
        // Handle review navigation
        if let (reviewId, _) = deepLinkService.activeReview {
            print("🔗 [ContentView] Navigating to review: \(reviewId)")
            selectedReviewId = reviewId
            Task {
                await loadReviewData(reviewId: reviewId)
            }
        }
        
        // Handle discovery navigation
        if let (discoveryId, _) = deepLinkService.activeDiscovery {
            print("🔗 [ContentView] Navigating to discovery: \(discoveryId)")
            selectedDiscoveryId = discoveryId
            Task {
                await loadDiscoveryData(discoveryId: discoveryId)
            }
        }
        
        // Handle comment navigation
        if let (commentId, parentType) = deepLinkService.activeComment {
            print("🔗 [ContentView] Navigating to comment: \(commentId)")
            targetCommentId = commentId as? UUID
            
            // Set the parent content based on the parent type
            switch parentType {
            case .review(let reviewId):
                selectedReviewId = reviewId
                Task {
                    await loadReviewData(reviewId: reviewId)
                    // For comment navigation, we want to show the review detail and then open comments
                    // The targetCommentId will be passed to the ReviewDetailView
                }
            case .discovery(let discoveryId):
                selectedDiscoveryId = discoveryId
                Task {
                    await loadDiscoveryData(discoveryId: discoveryId)
                    // For comment navigation, we want to show the discovery detail and then open comments
                    // The targetCommentId will be passed to the DiscoveryDetailView
                }
            }
        }
        
        // Handle profile navigation - Let HomeView handle this via fullScreenCover
        // ContentView will only handle review, discovery, and comment navigation
        if let profileId = deepLinkService.activeProfileID {
            print("🔗 [ContentView] Profile navigation detected, but HomeView will handle it")
            // Don't load profile data here - let HomeView handle it
        }
        
        // Clear the navigation state after a longer delay to ensure navigation completes
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            deepLinkService.clearPendingNavigation()
            isNavigating = false
        }
        
        // Add debugging information
        print("🔗 [ContentView] Deep link navigation completed")
        print("🔗 [ContentView] Selected review ID: \(selectedReviewId ?? "nil")")
        print("🔗 [ContentView] Selected discovery ID: \(selectedDiscoveryId ?? "nil")")
        print("🔗 [ContentView] Target comment ID: \(targetCommentId?.uuidString ?? "nil")")
    }
    
    // MARK: - Data Loading Functions
    
        private func loadReviewData(reviewId: String) async {
        print("🔗 [ContentView] Loading review data for ID: \(reviewId)")
        
        // Reset state first
        await MainActor.run {
            selectedReview = nil
            selectedDiscovery = nil
            showReviewDetail = false
            showDiscoveryDetail = false
        }
        
        // First try to load from user_favorites table
        do {
            let reviews: [UserFavorite] = try await SupabaseService.shared.client.database
                .from("user_favorites")
                .select("*, user:profiles(*)")
                .eq("id", value: reviewId)
                .execute()
                .value
            
            print("🔗 [ContentView] Found \(reviews.count) reviews in user_favorites")
            
            if let reviewData = reviews.first {
                print("🔗 [ContentView] Loading review: \(reviewData.title?.prefix(50) ?? "nil")...")
                await MainActor.run {
                    selectedReview = reviewData
                    showReviewDetail = true
                }
                return
            }
        } catch {
            print("❌ [ContentView] Failed to load from user_favorites table: \(error)")
        }
        
        // If not found in user_favorites, try discoveries table
        print("🔗 [ContentView] Review not found in user_favorites, trying discoveries table")
        do {
            let discoveries: [Discovery] = try await SupabaseService.shared.client.database
                .from("discoveries")
                .select("*, user:profiles(*)")
                .eq("id", value: reviewId)
                .execute()
                .value
            
            print("🔗 [ContentView] Found \(discoveries.count) discoveries")
            
            if let discovery = discoveries.first {
                print("🔗 [ContentView] Loading discovery: \(discovery.title?.prefix(50) ?? "nil")...")
                await MainActor.run {
                    selectedDiscovery = discovery
                    showDiscoveryDetail = true
                }
                return
            }
        } catch {
            print("❌ [ContentView] Failed to load from discoveries table: \(error)")
        }
        
        // If still not found, try the reviews table (if it exists)
        print("🔗 [ContentView] Not found in discoveries, trying reviews table")
        do {
            let reviews: [UserFavorite] = try await SupabaseService.shared.client.database
                .from("reviews")
                .select("*, user:profiles(*)")
                .eq("id", value: reviewId)
                .execute()
                .value
            
            print("🔗 [ContentView] Found \(reviews.count) reviews in reviews table")
            
            if let reviewData = reviews.first {
                print("🔗 [ContentView] Loading review: \(reviewData.title?.prefix(50) ?? "nil")...")
                await MainActor.run {
                    selectedReview = reviewData
                    showReviewDetail = true
                }
                return
            }
        } catch {
            print("❌ [ContentView] Failed to load from reviews table: \(error)")
        }
        
        print("❌ [ContentView] Could not find review or discovery with ID: \(reviewId) in any table")
        await MainActor.run {
            // Show user feedback that the content couldn't be found
            showReviewNotFoundAlertState()
            // Reset navigation state since we couldn't load the data
            deepLinkService.clearPendingNavigation()
            isNavigating = false
        }
    }
    
        private func loadDiscoveryData(discoveryId: String) async {
        print("🔗 [ContentView] Loading discovery data for ID: \(discoveryId)")
        
        // Reset state first
        await MainActor.run {
            selectedReview = nil
            selectedDiscovery = nil
            showReviewDetail = false
            showDiscoveryDetail = false
        }
        
        // Try to load from discoveries table
        do {
            let discoveries: [Discovery] = try await SupabaseService.shared.client.database
                .from("discoveries")
                .select("*, user:profiles(*)")
                .eq("id", value: discoveryId)
                .execute()
                .value
            
            print("🔗 [ContentView] Found \(discoveries.count) discoveries")
            
            if let discoveryData = discoveries.first {
                print("🔗 [ContentView] Loading discovery: \(discoveryData.title?.prefix(50) ?? "nil")...")
                await MainActor.run {
                    selectedDiscovery = discoveryData
                    showDiscoveryDetail = true
                }
                return
            }
        } catch {
            print("❌ [ContentView] Failed to load from discoveries table: \(error)")
        }
        
        // If not found in discoveries, try user_favorites table (in case it's actually a review)
        print("🔗 [ContentView] Discovery not found, trying user_favorites table")
        do {
            let reviews: [UserFavorite] = try await SupabaseService.shared.client.database
                .from("user_favorites")
                .select("*, user:profiles(*)")
                .eq("id", value: discoveryId)
                .execute()
                .value
            
            print("🔗 [ContentView] Found \(reviews.count) reviews in user_favorites")
            
            if let reviewData = reviews.first {
                print("🔗 [ContentView] Loading review instead: \(reviewData.title?.prefix(50) ?? "nil")...")
                await MainActor.run {
                    selectedReview = reviewData
                    showReviewDetail = true
                }
                return
            }
        } catch {
            print("❌ [ContentView] Failed to load from user_favorites table: \(error)")
        }
        
        print("❌ [ContentView] Could not find discovery with ID: \(discoveryId)")
        await MainActor.run {
            // Show user feedback that the discovery couldn't be found
            showDiscoveryNotFoundAlertState()
            // Reset navigation state since we couldn't load the data
            deepLinkService.clearPendingNavigation()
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
            } else {
                print("❌ [ContentView] Could not find profile with ID: \(userId)")
            }
        } catch {
            print("❌ [ContentView] Failed to load profile data: \(error)")
        }
    }
    
    // Comment navigation is now handled through ReviewDetailView and DiscoveryDetailView
    // which show the comments sheet with target comment highlighting
    
    // MARK: - Error Handling Alerts
    
    @State private var showReviewNotFoundAlert = false
    @State private var showDiscoveryNotFoundAlert = false
    @State private var showReviewLoadErrorAlert = false
    @State private var showDiscoveryLoadErrorAlert = false
    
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