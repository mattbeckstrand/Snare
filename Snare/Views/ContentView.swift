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
        // Navigation sheets for deep links
        .sheet(isPresented: $showReviewDetail) {
            if let review = selectedReview {
                ReviewDetailView(favorite: review, profile: review.user)
            }
        }
        .sheet(isPresented: $showDiscoveryDetail) {
            if let discovery = selectedDiscovery {
                DiscoveryDetailView(discovery: discovery, profile: discovery.user)
            }
        }
        .sheet(isPresented: $showUserProfile) {
            if let profile = selectedProfile {
                UserProfileView(userID: UUID(uuidString: profile.id) ?? UUID())
            }
        }
        .sheet(isPresented: $showComments) {
            if let commentId = targetCommentId {
                // We need to create a dummy comment and parent type for CommentDetailView
                let dummyComment = ReviewComment(
                    id: commentId,
                    reviewId: selectedReviewId ?? "",
                    authorId: UUID(),
                    content: "",
                    createdAt: Date(),
                    parentId: nil,
                    author: nil
                )
                let parentType: TwitterCommentRow.ParentType = selectedDiscoveryId != nil ? 
                    .discovery(id: selectedDiscoveryId!) : 
                    .review(id: selectedReviewId ?? "")
                CommentDetailView(comment: dummyComment, parent: parentType)
            }
        }
    }
    
    // MARK: - Deep Link Navigation Handler
    private func handleDeepLinkNavigation() {
        print("🔗 [ContentView] Handling deep link navigation")
        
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
                }
            case .discovery(let discoveryId):
                selectedDiscoveryId = discoveryId
                Task {
                    await loadDiscoveryData(discoveryId: discoveryId)
                }
            }
        }
        
        // Handle profile navigation
        if let profileId = deepLinkService.activeProfileID {
            print("🔗 [ContentView] Navigating to profile: \(profileId)")
            selectedUserId = profileId.uuidString
            Task {
                await loadProfileData(userId: profileId.uuidString)
            }
        }
        
        // Clear the navigation state
        deepLinkService.clearPendingNavigation()
    }
    
    // MARK: - Data Loading Functions
    
    private func loadReviewData(reviewId: String) async {
        do {
            let reviews: [UserFavorite] = try await SupabaseService.shared.client.database
                .from("user_favorites")
                .select("*, user:profiles(*)")
                .eq("id", value: reviewId)
                .execute()
                .value
            
            if let review = reviews.first {
                await MainActor.run {
                    selectedReview = review
                    showReviewDetail = true
                }
            }
        } catch {
            print("❌ [ContentView] Failed to load review data: \(error)")
        }
    }
    
    private func loadDiscoveryData(discoveryId: String) async {
        do {
            let discoveries: [Discovery] = try await SupabaseService.shared.client.database
                .from("discoveries")
                .select("*, user:profiles(*)")
                .eq("id", value: discoveryId)
                .execute()
                .value
            
            if let discovery = discoveries.first {
                await MainActor.run {
                    selectedDiscovery = discovery
                    showDiscoveryDetail = true
                }
            }
        } catch {
            print("❌ [ContentView] Failed to load discovery data: \(error)")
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
            print("❌ [ContentView] Failed to load profile data: \(error)")
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AuthViewModel())
        .environmentObject(DeepLinkService.shared)
} 