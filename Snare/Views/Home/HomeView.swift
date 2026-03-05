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
    // Keep cache manager as StateObject since it's a singleton and needs immediate access
    @StateObject private var homeViewCache = HomeViewCacheManager.shared
    @State private var selectedReviewItem: FeedItem? = nil
    @State private var autoFocusComposer = false
    // Removed to avoid presentation conflicts with ContentView
    // @State private var activeReviewForDetail: UserFavorite? = nil

    // Profile navigation now uses router.push(.userProfile(uuid))
    @State private var selectedSongForReview: Song? = nil
    @State private var showReviewModal = false
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedAlbumForDetail: Album? = nil
    @State private var selectedArtistForDetail: String? = nil
    @State private var selectedScenarioForResults: Scenario? = nil
    @State private var showDiscoverySheet = false
    @State private var discoveryToShare: (type: String, song: Song?, album: Album?, artist: String?)? = nil
    @State private var showSongSelectionForReview = false
    @State private var showScenarioCompose = false
    @State private var showCreateChooser = false
    @State private var showRefreshError = false
    
    @State private var showMessages = false
    @State private var messagesUnreadCount = 0
    @State private var showSupport = false
    // New Releases state (owned by HomeView so it persists across feed switches)
    @State private var newAlbums: [Album] = []
    @State private var showAllNewReleases: Bool = false


    
    // One-time gate to avoid duplicate initial preloads
    @State private var didRunInitialPreload = false
    // Feed toggle: 0 = Following, 1 = For You (default For You for new users)
    @State private var selectedFeedSegment: Int = 1
    var body: some View {
        viewWithSheetsAndCovers
    }

    @StateObject private var router = SnareRouter()
    @Namespace private var heroNamespace

    private var homeViewContent: some View {
        NavigationStack(path: $router.path) {
            ScrollViewReader { proxy in
                ZStack {
                    AppColors.background.ignoresSafeArea(edges: .top)
                    
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            headerSection
                                .id("home_top_anchor")
                                .offset(y: -scrollOffset * 0.05)
                            
                            content
                            
                        }
                    }
                    .scrollIndicators(.hidden)
                    .background(Color.clear) // Prevent gray overlay during refresh
                    .coordinateSpace(name: "scroll")
                    .onPreferenceChange(ScrollOffsetPreferenceKey.self) { value in
                        scrollOffset = value
                    }
                    .refreshable {
                        await performRefresh()
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .HomeTabReselected)) { _ in
                        withAnimation(.snareNavigation) {
                            proxy.scrollTo("home_top_anchor", anchor: .top)
                        }
                    }
    #if canImport(UIKit)
                    .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                        Task {
                            await viewModel.refreshForYouDelta()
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
                                
                                
                                // The plus button (stays in original position)
                                FrostedCircleButton(systemName: "plus") {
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
                                .transition(.snareToast)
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
                
                
                
                // All data loading happens in background to avoid blocking UI
                if !didRunInitialPreload {
                    didRunInitialPreload = true
                    Task.detached(priority: .userInitiated) {
                        let __perf_start = CFAbsoluteTimeGetCurrent()
                        // Load cached data in parallel (preserving existing caching behavior)
                        await withTaskGroup(of: Void.self) { group in
                            group.addTask {
                                let _ = await homeViewCache.getFollowingActivity(forceRefresh: false)
                            }
                            group.addTask {
                                let _ = await homeViewCache.getRecentlyPlayed()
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
                        // Avatar carousel removed from Home; no freeze required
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
                    // Switched to For You: ensure freshness
                    Task { await vm.refreshForYouDelta() }
                }
                
            }
            .onReceive(NotificationCenter.default.publisher(for: .followingActivityUpdated)) { _ in
                print("[HomeView] NOTIFICATION: followingActivityUpdated received at \(Date()) - cache has \(homeViewCache.cachedFollowingActivity.count) items")
                // This notification should trigger UI refresh when background fetch completes
            }
            .onReceive(NotificationCenter.default.publisher(for: .dismissSongSelection)) { _ in
                showSongSelectionForReview = false
            }
            
            // Modern navigation handling for profile navigation
            .onChange(of: selectedProfileId) { profileId in
                if let profileId = profileId,
                   let uuid = UUID(uuidString: profileId) {
                    router.push(.userProfile(uuid))
                    selectedProfileId = nil
                }
            }
        }
        .environment(\.heroNamespace, heroNamespace)
        .navigationDestination(for: SnareDestination.self) { destination in
            SnareDestinationResolver(destination: destination)
                .environmentObject(authViewModel)
        }
        .background(navigationLinks)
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
                
                DispatchQueue.main.async {
                    self.router.push(.userProfile(profileId))
                    self.deepLinkService.pendingProfileNavigation = nil
                }
            }
        }
        // Handle direct profile navigation requests (e.g., mentions tapped in feed)
        .onReceive(deepLinkService.$activeProfileID) { profileId in
            if let profileId = profileId {
                // Present profile directly when not in a sheet context
                DispatchQueue.main.async {
                    self.router.push(.userProfile(profileId))
                    // Clear the active profile id to avoid duplicate presentations
                    deepLinkService.activeProfileID = nil
                }
            }
        }
        .confirmationDialog("Create", isPresented: $showCreateChooser, titleVisibility: .visible) {
            Button("Write a Review") {
                // Dismiss the chooser first to avoid a presentation race, then present selector
                showCreateChooser = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    showSongSelectionForReview = true
                }
            }
            Button("Start Scenario Post") { showScenarioCompose = true }
            Button("Cancel", role: .cancel) { }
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
    
    @ViewBuilder
    private var viewWithSheetsAndCovers: some View {
        homeViewContent
            .sheet(item: $selectedFeedItem) { item in
                switch item {
                case .discovery(let discovery, let profile):
                    DiscoveryDetailView(discovery: discovery, profile: profile, targetCommentId: nil)
                        .environmentObject(authViewModel)
                        .presentationBackground(.ultraThinMaterial)
                default:
                    PostDetailSheet(feedItem: item)
                        .environmentObject(authViewModel)
                        .presentationBackground(.ultraThinMaterial)
                }
            }
            .sheet(item: $selectedScenarioForResults) { scenario in
                ScenarioResultsView(scenario: scenario)
            }
            // Full review detail view in Reels style
            .fullScreenCover(item: $selectedReviewItem, onDismiss: {
                autoFocusComposer = false
            }) { item in
                Group {
                    switch item {
                    case .review(let review, let profile):
                        NavigationStack {
                            ReviewDetailView(favorite: review, profile: profile, autoFocus: autoFocusComposer, targetCommentId: nil)
                                .environmentObject(authViewModel)
                        }
                    case .discovery(let discovery, let profile):
                        NavigationStack {
                            DiscoveryDetailView(discovery: discovery, profile: profile, targetCommentId: nil)
                                .environmentObject(authViewModel)
                        }
                    default:
                        EmptyView()
                    }
                }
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
            .fullScreenCover(isPresented: $showSongSelectionForReview) {
                ReviewYourMusicView(viewModel: ProfileViewModel.shared)
                    .environmentObject(authViewModel)
            }
            .fullScreenCover(isPresented: $showScenarioCompose) {
                ScenarioComposeSheet()
                    .environmentObject(authViewModel)
            }
            .fullScreenCover(isPresented: $showMessages) {
                MessagesView()
            }
            .sheet(isPresented: $showSupport) {
                FeatureRequestsSheet()
            }
    }
    
    @ViewBuilder
    private var navigationLinks: some View {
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
    }
    
    
    private var headerSection: some View {
        HomeHeaderView(
            messagesUnreadCount: messagesUnreadCount,
            onTapMessages: { showMessages = true },
            onTapSupport: { showSupport = true }
        )
    }
    
    @ViewBuilder
    private var content: some View {
        VStack(spacing: 16) {

                                // Show existing content during refresh - less aggressive loading
                    if homeViewCache.cachedFollowingActivity.isEmpty && homeViewCache.isFeedLoading && !homeViewCache.hasAnyCachedData {
                        VStack {
                            // Use the skeleton for the feed as well
                            ForEach(0..<3) { _ in
                                FeedCardSkeleton()
                            }
                            Spacer()
                        }
                    } else {
                // Recently Played Section
                VStack(spacing: 2) {
                    // Header removed per design request
                    
                    // Avatar carousel removed from Home
                
                // New Releases (static across feeds)
                newReleasesCarousel

                // Feed selector below New Releases
                HomeFeedSelector(selectedFeedSegment: $selectedFeedSegment)
                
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
                    .transition(.snareNotificationBanner)
                }
                
                // Removed segmented control; dropdown added in header
                
                // Feed Section (Following or For You)
                HomeFeedView(viewModel: viewModel, homeViewCache: homeViewCache, selectedFeedSegment: $selectedFeedSegment, selectedScenarioForResults: $selectedScenarioForResults, selectedProfileId: $selectedProfileId, selectedReviewItem: $selectedReviewItem, autoFocusComposer: $autoFocusComposer)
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
    


            private func performRefresh() async {
        print("[ManualRefresh] start at \(Date())")
        // Run refresh only for the active tab to avoid cross-feed interference
        if selectedFeedSegment == 1 {
            // For You only
            await viewModel.manualForYouRefreshPruneThenDeltaOrFull(maxValidateCount: 20)
        } else {
            // Following only
            await homeViewCache.pauseFollowingFetchForPrune()
            await homeViewCache.validateTopFollowingItemsExistence(maxCount: 20)
            await homeViewCache.pruneDeletedFollowingItems(maxCount: 50, source: "manual_refresh")
            // Background following updates
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    let _ = await homeViewCache.getFollowingActivity(forceRefresh: true)
                    await MainActor.run { }
                }
                group.addTask { await homeViewCache.updateRecentPlaysData() }
            }
        }
        print("[ManualRefresh] done at \(Date())")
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

// MARK: - New Releases carousel (static across feeds)
private extension HomeView {
    @ViewBuilder
    var newReleasesCarousel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("New Releases")
                    .appTextStyle(.sectionTitle)
                Spacer()
                Button("See more") { showAllNewReleases = true }
                    .appTextStyle(.secondary)
            }
            .padding(.horizontal, 8)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    let tileSize: CGFloat = 112
                    ForEach(Array(newAlbums.prefix(18).enumerated()), id: \.offset) { index, album in
                        NavigationLink(destination: AlbumDetailView(album: album)) {
                            ArtworkView(item: .album(name: album.title, artist: album.artist, url: album.artworkUrl))
                                .aspectRatio(1, contentMode: .fill)
                                .frame(width: tileSize, height: tileSize)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(Color.secondary.opacity(0.1), lineWidth: 0.5)
                                )
                        }
                        .buttonStyle(PlainButtonStyle())
                        .padding(.leading, index == 0 ? 8 : 0)
                        .padding(.trailing, index == min(newAlbums.count, 18) - 1 ? 8 : 0)
                    }
                }
            }
        }
        .padding(.vertical, 6)
        .sheet(isPresented: $showAllNewReleases) {
            NewReleasesSheet(preloadedAlbums: newAlbums)
        }
        .task { await loadNewAlbumsIfNeeded() }
    }

    func loadNewAlbumsIfNeeded() async {
        if newAlbums.isEmpty {
            do {
                let albums = try await DiscoveryService.shared.fetchNewReleases(limit: 12)
                await MainActor.run { self.newAlbums = albums }
            } catch {
                // keep empty silently
            }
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

