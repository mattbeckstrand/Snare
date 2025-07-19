import SwiftUI

struct ContentView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var deepLinkService: DeepLinkService
    var userProfile: Profile?
    @StateObject private var platformAuthViewModel = MusicPlatformAuthViewModel.shared
    @StateObject private var notificationService = NotificationService.shared
    
    // Navigation state for deep links
    @State private var selectedTab = 0
    @State private var showReviewDetail = false
    @State private var showUserProfile = false
    @State private var showComments = false
    @State private var showSongDetail = false
    @State private var showAlbumDetail = false
    @State private var showArtistDetail = false
    @State private var showActivityFeed = false
    @State private var showMessages = false
    
    // Data for navigation
    @State private var selectedReview: UserFavorite?
    @State private var selectedProfile: Profile?
    @State private var selectedSong: Song?
    @State private var selectedAlbum: Album?
    @State private var selectedArtist: String?
    @State private var selectedReviewId: String?
    @State private var selectedUserId: String?
    @State private var targetCommentId: UUID?
    
    var body: some View {
        NavigationStack {
            TabView(selection: $selectedTab) {
                HomeView()
                    .tabItem { Label("Home", systemImage: "house") }
                    .tag(0)
                DiscoverView()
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
            // Fetch notifications for badge count
            Task {
                await notificationService.fetchNotifications()
            }
        }
        // Navigation sheets for deep links
    }
}

#Preview {
    ContentView()
        .environmentObject(AuthViewModel())
        .environmentObject(DeepLinkService.shared)
} 