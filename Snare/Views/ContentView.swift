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
                // Use original ProfileView for current user
                ProfileView(homeViewModel: HomeViewModelFactory.create())
                .tabItem { 
                    Label("Profile", systemImage: "person")
                }
                .badge(notificationService.unreadCount > 0 ? notificationService.unreadCount : 0)
                .tag(2)
            }
        }
        .environmentObject(platformAuthViewModel)
        .onReceive(deepLinkService.$shouldNavigate) { shouldNavigate in
            if shouldNavigate {
                handleDeepLinkNavigation()
            }
        }
        .onReceive(deepLinkService.$pendingDestination) { destination in
            if let destination = destination {
                prepareNavigation(for: destination)
            }
        }
        .onAppear {
            // Fetch notifications for badge count
            Task {
                await notificationService.fetchNotifications()
            }
        }
        // Navigation sheets for deep links
        .fullScreenCover(isPresented: $showReviewDetail) {
            if let review = selectedReview {
                NavigationView {
                    let startingItem: SimpleReviewFeed.StartingItem? = {
                        switch review.itemType {
                        case "song":
                            if let song = review.toSong() { return .song(song) }
                        case "album":
                            if let album = review.toAlbum() { return .album(album) }
                        case "artist":
                            if let artistName = review.title { return .artist(artistName) }
                        default: break
                        }
                        return nil
                    }()
                    SimpleReviewFeed(
                        filter: .all,
                        title: "Reviews",
                        onReviewTapped: { _, _ in },
                        onUserTapped: { profile in
                            selectedProfile = profile
                            showUserProfile = true
                        },
                        startingItem: startingItem,
                        targetReviewId: review.id // Pass the review ID directly for reliable deep linking
                    )
                    .environmentObject(authViewModel)
                }
            }
        }
        .sheet(isPresented: $showUserProfile) {
            if let userId = selectedUserId, let uuid = UUID(uuidString: userId) {
                                    ProfileNavigationHelper.profileView(for: uuid)
                    .environmentObject(authViewModel)
            }
        }
        .sheet(isPresented: $showComments) {
            if let review = selectedReview {
                ReviewCommentsSheet(
                    review: review,
                    commentCount: .constant(0),
                    onDismiss: { showComments = false },
                    targetCommentId: targetCommentId
                )
            }
        }
        .sheet(isPresented: $showSongDetail) {
            if let song = selectedSong {
                NavigationView {
                    MediaDetailView(
                        mediaType: .song(song),
                        isOwner: false,
                        userFavorite: nil,
                        onDelete: { },
                        onDone: { showSongDetail = false }
                    )
                    .environmentObject(authViewModel)
                }
            }
        }
        .sheet(isPresented: $showAlbumDetail) {
            if let album = selectedAlbum {
                NavigationView {
                    MediaDetailView(
                        mediaType: .album(album),
                        isOwner: false,
                        userFavorite: nil,
                        onDelete: { },
                        onDone: { showAlbumDetail = false }
                    )
                    .environmentObject(authViewModel)
                }
            }
        }
        .sheet(isPresented: $showArtistDetail) {
            if let artist = selectedArtist {
                NavigationView {
                    MediaDetailView(
                        mediaType: .artist(artist),
                        isOwner: false,
                        userFavorite: nil,
                        onDelete: { },
                        onDone: { showArtistDetail = false }
                    )
                    .environmentObject(authViewModel)
                }
            }
        }
    }
    
    // MARK: - Deep Link Navigation
    
    private func handleDeepLinkNavigation() {
        guard let destination = deepLinkService.pendingDestination else { return }
        
        print("🔗 [ContentView] Handling navigation to: \(destination)")
        
        switch destination {
        case .reviewDetail(let reviewId):
            navigateToReviewDetail(reviewId: reviewId)
        case .userProfile(let userId):
            navigateToUserProfile(userId: userId)
        case .comments(let reviewId, let targetCommentId):
            navigateToComments(reviewId: reviewId, targetCommentId: targetCommentId)
        case .songDetail(let songId):
            navigateToSongDetail(songId: songId)
        case .albumDetail(let albumId):
            navigateToAlbumDetail(albumId: albumId)
        case .artistDetail(let artistName):
            navigateToArtistDetail(artistName: artistName)
        case .activityFeed:
            navigateToActivityFeed()
        case .messages:
            navigateToMessages()
        }
        
        // Clear the pending navigation
        deepLinkService.clearPendingNavigation()
    }
    
    private func prepareNavigation(for destination: NavigationDestination) {
        print("🔗 [ContentView] Preparing navigation for: \(destination)")
        
        Task {
            switch destination {
            case .reviewDetail(let reviewId):
                await prepareReviewDetail(reviewId: reviewId)
            case .userProfile(let userId):
                await prepareUserProfile(userId: userId)
            case .comments(let reviewId, _):
                await prepareComments(reviewId: reviewId)
            case .songDetail(let songId):
                await prepareSongDetail(songId: songId)
            case .albumDetail(let albumId):
                await prepareAlbumDetail(albumId: albumId)
            case .artistDetail(let artistName):
                prepareArtistDetail(artistName: artistName)
            case .activityFeed, .messages:
                // These don't need preparation
                break
            }
        }
    }
    
    // MARK: - Navigation Preparation
    
    private func prepareReviewDetail(reviewId: String) async {
        do {
            let review = try await UnifiedReviewService.shared.fetchReviewById(reviewId)
            await MainActor.run {
                selectedReview = review
            }
        } catch {
            print("❌ [ContentView] Failed to fetch review: \(error)")
        }
    }
    
    private func prepareUserProfile(userId: String) async {
        do {
            let profile = try await ProfileService.shared.fetchUserProfile(userId: userId)
            await MainActor.run {
                selectedProfile = profile
                selectedUserId = userId
            }
        } catch {
            print("❌ [ContentView] Failed to fetch user profile: \(error)")
        }
    }
    
    private func prepareComments(reviewId: String) async {
        do {
            let review = try await UnifiedReviewService.shared.fetchReviewById(reviewId)
            await MainActor.run {
                selectedReview = review
            }
        } catch {
            print("❌ [ContentView] Failed to fetch review for comments: \(error)")
        }
    }
    
    private func prepareSongDetail(songId: String) async {
        // This would need to be implemented based on your song service
        // For now, we'll use a placeholder
        print("🔗 [ContentView] Song detail preparation not implemented yet")
    }
    
    private func prepareAlbumDetail(albumId: String) async {
        // This would need to be implemented based on your album service
        print("🔗 [ContentView] Album detail preparation not implemented yet")
    }
    
    private func prepareArtistDetail(artistName: String) {
        selectedArtist = artistName
    }
    
    // MARK: - Navigation Execution
    
    private func navigateToReviewDetail(reviewId: String) {
        selectedReviewId = reviewId
        showReviewDetail = true
    }
    
    private func navigateToUserProfile(userId: String) {
        selectedUserId = userId
        showUserProfile = true
    }
    
    private func navigateToComments(reviewId: String, targetCommentId: UUID?) {
        selectedReviewId = reviewId
        self.targetCommentId = targetCommentId
        showComments = true
    }
    
    private func navigateToSongDetail(songId: String) {
        // This would need to be implemented based on your song service
        print("🔗 [ContentView] Song detail navigation not implemented yet")
    }
    
    private func navigateToAlbumDetail(albumId: String) {
        // This would need to be implemented based on your album service
        print("🔗 [ContentView] Album detail navigation not implemented yet")
    }
    
    private func navigateToArtistDetail(artistName: String) {
        selectedArtist = artistName
        showArtistDetail = true
    }
    
    private func navigateToActivityFeed() {
        // Navigate to home tab and show activity feed
        selectedTab = 0
        showActivityFeed = true
    }
    
    private func navigateToMessages() {
        // This would need to be implemented when messaging is available
        print("🔗 [ContentView] Messages navigation not implemented yet")
    }
}

#Preview {
    ContentView()
        .environmentObject(AuthViewModel())
        .environmentObject(DeepLinkService.shared)
} 