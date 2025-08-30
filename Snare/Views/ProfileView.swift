import SwiftUI
import Combine
import Foundation
import PhotosUI

#if canImport(UIKit)
import UIKit
#endif

struct EditableProfile: Identifiable {
    var id: String { userID }
    var userID: String
    var name: String
    var bio: String
    var image: UIImage?
}

struct IdentifiableString: Identifiable, Equatable {
    let id: String
    var value: String
    init(_ value: String) {
        self.value = value
        self.id = value
    }
}

struct ProfileView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var musicPlatformAuthViewModel: MusicPlatformAuthViewModel
    @ObservedObject private var viewModel = ProfileViewModel.shared
    @ObservedObject var homeViewModel: HomeViewModel
    @StateObject private var notificationService = NotificationService.shared
    
    // State for showing various sheets
    @State private var activeSheet: ActiveSheet?
    @State private var selectedFavoritesTab: FavoritesTab = .songs
    @State private var selectedSong: Song?
    @State private var selectedAlbum: Album?
    @State private var selectedArtist: String?
    @State private var refreshTrigger: Bool = false
    @State private var showSongReviews = false
    @State private var showAlbumReviews = false
    @State private var showArtistReviews = false
    @State private var startingSong: Song?
    @State private var startingAlbum: Album?
    @State private var startingArtist: String?
    @State private var showMediaDetail = false
    @State private var selectedMediaDetail: MediaDetailView.MediaType?
    @State private var selectedSongForDetail: Song? = nil
    @State private var pendingSongForDetail: Song? = nil
    @State private var showReviewCreation = false
    @State private var showRepliesSearch = false
    @State private var repliesSearchText = ""

    // New: Selected review to display in ReviewDetailView
    @State private var selectedReviewForDetail: UserFavorite? = nil

    // New: Selected discovery to display in DiscoveryDetailView
    @State private var activeDiscoveryForDetail: Discovery? = nil
    
    // Replies tab navigation state (separate from DeepLinkService to avoid conflicts)
    @State private var repliesNavigationState: RepliesNavigationState? = nil

    @State private var showPlaylistSelector = false
    
    // Followers/Following navigation state
    @State private var showFollowers = false
    @State private var showFollowing = false
    
    // Ratings state for the favorite views
    @State private var songRatings: [UUID: Double] = [:]
    @State private var albumRatings: [String: Double] = [:]
    @State private var artistRatings: [String: Double] = [:]

    // Cache tab numbers to prevent bouncing
    @State private var cachedTabNumbers: [ProfileTab: String] = [:]

    // New: Interactive stats tab
    enum ProfileTab: String, CaseIterable {
        case listens = "Listens"
        case reviews = "Reviews"
        case playlists = "Playlists"
        case replies = "Replies"
    }
    
    // Computed property to filter available tabs based on platform connections
    private var availableTabs: [ProfileTab] {
        // Check if user has any active platform connections in the database
        let hasDatabaseConnections = !viewModel.platformConnections.isEmpty
        
        // Check system-level authorization status for current user - only count as authorized if we have actual working connections
        // For Apple Music, we need both system authorization AND a database connection to ensure it's actually working
        let hasSystemAuthorization = (musicPlatformAuthViewModel.isSpotifyAuthorized && viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "spotify" }) ||
            (musicPlatformAuthViewModel.isAppleMusicAuthorized && viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" })
        
        // NEW LOGIC: Only Apple Music users get all tabs, everyone else gets Reviews and Replies only
        let hasAppleMusic = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
        
        // Determine available tabs based on platform - simplified logic to prevent glitching
        if hasAppleMusic {
            // Apple Music users get all tabs
            return ProfileTab.allCases
        } else {
            // Spotify users and users with no connections get only Reviews and Replies
            return [.reviews, .replies]
        }
    }
    
    @State private var selectedProfileTab: ProfileTab = .reviews
    @State private var hasInitializedTabs = false

    // MARK: - ActiveSheet Enum
    enum ActiveSheet: Identifiable {
        case musicHistory, editProfile, followRequests
        case favoriteSongs, favoriteAlbums, favoriteArtists, recentlyPlayed
        
        var id: Self { self }
    }
    
    // MARK: - Replies Navigation State
    enum RepliesNavigationState: Identifiable, Equatable {
        case review(String) // reviewId
        case discovery(String) // discoveryId
        case comment(UUID, TwitterCommentRow.ParentType) // commentId, parentType
        
        var id: String {
            switch self {
            case .review(let reviewId): return "review-\(reviewId)"
            case .discovery(let discoveryId): return "discovery-\(discoveryId)"
            case .comment(let commentId, let parentType): return "comment-\(commentId)-\(parentType)"
            }
        }
        
        static func == (lhs: RepliesNavigationState, rhs: RepliesNavigationState) -> Bool {
            switch (lhs, rhs) {
            case (.review(let lhsId), .review(let rhsId)):
                return lhsId == rhsId
            case (.discovery(let lhsId), .discovery(let rhsId)):
                return lhsId == rhsId
            case (.comment(let lhsId, let lhsParent), .comment(let rhsId, let rhsParent)):
                return lhsId == rhsId && lhsParent == rhsParent
            default:
                return false
            }
        }
    }
    
    // Helper: rolling 30-day listens count - use the same logic as ModernListeningHistoryView
    private var rollingListensCount: Int {
        // Use the total listening history count from the database for accuracy
        // Only return the count if listening history has been loaded
        return viewModel.totalListeningHistoryCount
    }
    // Helper: reviews count - use actual user favorites count
    private var reviewsCount: Int {
        return viewModel.userFavorites.count
    }

    
    // Helper: tab number - smooth loading with cached values to prevent glitchy behavior
    private func tabNumber(for tab: ProfileTab) -> String {
        // Return cached value if available to prevent recalculation on every render
        if let cached = cachedTabNumbers[tab] {
            return cached
        }
        
        let number = calculateTabNumber(for: tab)
        cachedTabNumbers[tab] = number
        return number
    }
    
    // Separate calculation function for tab numbers
    private func calculateTabNumber(for tab: ProfileTab) -> String {
        // Always return a stable number once we have any data
        // This prevents the bouncing between placeholder and actual values
        
        switch tab {
        case .listens:
            // Check if user has access to listening history features
            let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
            
            if !hasAccess {
                return "0" // Stable value for non-Apple Music users
            }
            
            // Return cached count immediately if available
            if viewModel.totalListeningHistoryCount > 0 {
                return "\(viewModel.totalListeningHistoryCount)"
            } else if !viewModel.listeningHistory.isEmpty {
                return "\(viewModel.listeningHistory.count)"
            } else {
                return "0" // Stable fallback instead of "—"
            }
            
        case .reviews:
            // Always return a stable number
            return "\(max(reviewsCount, 0))"
            
        case .playlists:
            let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
            
            if !hasAccess {
                return "0" // Stable value for non-Apple Music users
            }
            
            // Return cached count immediately
            let selectedPlaylistIds = Set(UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds") ?? [])
            return "\(selectedPlaylistIds.count)"
            
        case .replies:
            // Always return a stable number
            return "\(max(viewModel.replyCount, 0))"
        }
    }
    
    // Helper: get connected platforms
    private func getConnectedPlatforms() -> [String] {
        var platforms: [String] = []
        
        // Check platform connections from the view model
        for connection in viewModel.platformConnections {
            if connection.isActive {
                if let platform = connection.platform {
                    platforms.append(platform.name)
                } else {
                    // Fallback based on platform ID if platform object is not loaded
                    if connection.platformId.uuidString == "b715612c-4085-45a6-9894-83c77448d6e5" {
                        platforms.append("Spotify")
                    } else if connection.platformId.uuidString == "245d86e8-4d9a-4e6b-8c6c-551b3830f4af" {
                        platforms.append("Apple Music")
                    }
                }
            }
        }
        
        return platforms
    }
    
    // Helper: get platform logo view
    @ViewBuilder
    private func platformLogo(for platform: String) -> some View {
        switch platform.lowercased() {
        case "apple music":
            Image(systemName: "applelogo")
                .appTextStyle(.body)
                .foregroundColor(.primary)
        case "spotify":
            Image(systemName: "dot.radiowaves.left.and.right")
                .appTextStyle(.body)
                .foregroundColor(.green)
        default:
            HStack(spacing: 4) {
                Image(systemName: "music.note")
                    .appTextStyle(.body)
                    .foregroundColor(.gray)
                Text(platform)
                    .appTextStyle(.secondary)
                    .foregroundColor(.gray)
            }
        }
    }
    
    enum FavoritesTab: String, CaseIterable {
        case songs, albums, artists
        var icon: String {
            switch self {
            case .songs: return "music.note"
            case .albums: return "square.stack"
            case .artists: return "person.2.fill"
            }
        }
        var label: String {
            switch self {
            case .songs: return "Songs"
            case .albums: return "Albums"
            case .artists: return "Artists"
            }
        }
    }
    
    // MARK: - Computed Properties
    
    private var headerButtons: some View {
        HStack {
            Spacer()
            HStack(spacing: 12) {
                Button(action: {
                    NotificationCenter.default.post(name: NSNotification.Name("ShowNotifications"), object: nil)
                }) {
                    ZStack {
                        Image(systemName: "bell")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.primary)
                            .frame(width: 32, height: 32)
                            .background(
                                Circle()
                                    .fill(Color(.systemGray6))
                            )
                        
                        // Notification badge (red dot)
                        if notificationService.unreadCount > 0 {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 8, height: 8)
                                .offset(x: 12, y: -12)
                                .onAppear {
                                }
                        }
                    }
                }
                
                Button(action: {
                    activeSheet = .editProfile
                }) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.primary)
                        .frame(width: 32, height: 32)
                        .background(
                            Circle()
                                .fill(Color(.systemGray6))
                        )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
    }
    
    private var followersFollowingCounts: some View {
        HStack(spacing: 16) {
            Button(action: { showFollowers = true }) {
                HStack(spacing: 4) {
                    Text("\(viewModel.followerCount)")
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.primary)
                    Text("followers")
                        .appTextStyle(.caption)
                        .foregroundColor(.gray)
                }
            }
            .buttonStyle(PlainButtonStyle())
            
            Button(action: { showFollowing = true }) {
                HStack(spacing: 4) {
                    Text("\(viewModel.followingCount)")
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.primary)
                    Text("following")
                        .appTextStyle(.caption)
                        .foregroundColor(.gray)
                }
            }
            .buttonStyle(PlainButtonStyle())
        }
    }
    
    private var connectedPlatforms: some View {
        Group {
            // Only show platform logos if user has access to listening history features - only Apple Music users get full access
            let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
            
            if hasAccess && !getConnectedPlatforms().isEmpty {
                HStack(spacing: 8) {
                    ForEach(getConnectedPlatforms(), id: \.self) { platform in
                        platformLogo(for: platform)
                    }
                }
                .padding(.leading, 12)
            }
        }
    }
    
    private var contextButtons: some View {
        Group {
            if selectedProfileTab == .reviews {
                reviewsContextButtons
            } else if selectedProfileTab == .listens {
                let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
                
                if hasAccess {
                    listensContextButtons
                } else {
                    EmptyView()
                }
            } else if selectedProfileTab == .playlists {
                let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
                
                if hasAccess {
                    playlistsContextButtons
                } else {
                    EmptyView()
                }
            } else if selectedProfileTab == .replies {
                repliesContextButtons
            }
        }
    }
    
    private var reviewsContextButtons: some View {
        HStack {
            followersFollowingCounts
            connectedPlatforms
            Spacer()
            Button(action: { showReviewCreation.toggle() }) {
                HStack(spacing: 6) {
                    Image(systemName: showReviewCreation ? "minus" : "plus")
                        .appTextStyle(.secondary)
                    Text(showReviewCreation ? "Cancel" : "Add Review")
                        .appTextStyle(.secondary)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color(hex: "#007AFF"))
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
    
    private var listensContextButtons: some View {
        HStack {
            followersFollowingCounts
            connectedPlatforms
            Spacer()
            Button(action: { activeSheet = .recentlyPlayed }) {
                HStack(spacing: 6) {
                    Text("Recently Listened")
                    .appTextStyle(.secondary)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color(hex: "#007AFF"))
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
    
    private var playlistsContextButtons: some View {
        HStack {
            followersFollowingCounts
            connectedPlatforms
            Spacer()
            Button(action: { 
                // Ensure playlists are loaded before showing selector
                Task {
                    await viewModel.fetchPlaylists()
                }
                showPlaylistSelector = true 
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .appTextStyle(.secondary)
                    Text("Add Playlists")
                        .appTextStyle(.secondary)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color(hex: "#007AFF"))
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
    
    private var repliesContextButtons: some View {
        HStack {
            followersFollowingCounts
            connectedPlatforms
            Spacer()
            Button(action: { showRepliesSearch.toggle() }) {
                HStack(spacing: 6) {
                    Image(systemName: showRepliesSearch ? "xmark" : "magnifyingglass")
                        .appTextStyle(.secondary)
                    Text(showRepliesSearch ? "Cancel" : "Search")
                        .appTextStyle(.secondary)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color(hex: "#007AFF"))
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
    
    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(availableTabs, id: \.self) { tab in
                tabButton(for: tab)
            }
        }
        .padding(.top, 6)
    }
    
    private func tabButton(for tab: ProfileTab) -> some View {
        Button(action: { 
            selectedProfileTab = tab
            // Refresh reply count when replies tab is selected
            if tab == .replies {
                Task {
                    await viewModel.forceRefreshReplyCount()
                    clearTabNumberCache() // Clear cache to update numbers
                }
            }
            // Sync playlists to database when playlists tab is selected
            if tab == .playlists {
                Task {
                    await viewModel.syncPlaylistsToDatabase()
                    clearTabNumberCache() // Clear cache to update numbers
                }
            }
        }) {
            VStack(spacing: 1) {
                // Show number above label with smooth transitions
                let tabNumberText = tabNumber(for: tab)
                let isLoading = tabNumberText == "..."
                
                Text(tabNumberText)
                    .appTextStyle(.body)
                    .foregroundColor(selectedProfileTab == tab ? .primary : .secondary)
                    .animation(.easeInOut(duration: 0.2), value: tabNumberText)
                    .transition(.opacity.combined(with: .scale(0.9)))
                    .modifier(LoadingIndicatorModifier(isLoading: isLoading))
                
                Text(tab.rawValue)
                    .appTextStyle(.footnote)
                    .foregroundColor(selectedProfileTab == tab ? .primary : .secondary)
                
                if selectedProfileTab == tab {
                    Rectangle()
                        .fill(Color.blue)
                        .frame(height: 2)
                        .padding(.top, 2)
                        .transition(.opacity.combined(with: .move(edge: .leading)))
                } else {
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: 2)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
    
    private var repliesSearchBar: some View {
        Group {
            if selectedProfileTab == .replies && showRepliesSearch {
                HStack {
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .appTextStyle(.body)
                            .foregroundColor(.secondary)
                        
                        TextField("Search replies...", text: $repliesSearchText)
                            .appTextStyle(.body)
                            .textFieldStyle(PlainTextFieldStyle())
                        
                        if !repliesSearchText.isEmpty {
                            Button(action: { repliesSearchText = "" }) {
                                Image(systemName: "xmark.circle.fill")
                                    .appTextStyle(.body)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.systemGray6))
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
        }
    }
    
    private var mainContent: some View {
        Group {
            if selectedProfileTab == .listens {
                let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
                
                if hasAccess {
                    ListensWrappedView(viewModel: viewModel)
                        .padding(.top, 12)
                } else {
                    EmptyView()
                }
            } else if selectedProfileTab == .reviews {
                UnifiedReviewsView(
                    viewModel: viewModel,
                    showReviewCreation: $showReviewCreation
                )
            } else if selectedProfileTab == .playlists {
                let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
                
                if hasAccess {
                    PlaylistsView(viewModel: viewModel)
                        .padding(.top, 0)
                } else {
                    EmptyView()
                }
            } else if selectedProfileTab == .replies {
                RepliesView(
                    viewModel: viewModel, 
                    searchText: repliesSearchText, 
                    navigationState: $repliesNavigationState,
                    selectedReviewForDetail: $selectedReviewForDetail,
                    activeDiscoveryForDetail: $activeDiscoveryForDetail
                )
                .padding(.top, 0)
            }
        }
    }
    
    private func navigateToNextTab() {
        let allTabs = availableTabs
        guard let currentIndex = allTabs.firstIndex(of: selectedProfileTab) else { return }
        
        let nextIndex = (currentIndex + 1) % allTabs.count
        selectedProfileTab = allTabs[nextIndex]
        
        // Refresh reply count when switching to replies tab
        if selectedProfileTab == .replies {
            Task {
                await viewModel.forceRefreshReplyCount()
                clearTabNumberCache() // Clear cache to update numbers
            }
        }
        // Sync playlists to database when switching to playlists tab
        if selectedProfileTab == .playlists {
            Task {
                await viewModel.syncPlaylistsToDatabase()
                clearTabNumberCache() // Clear cache to update numbers
            }
        }
    }
    
    private func navigateToPreviousTab() {
        let allTabs = availableTabs
        guard let currentIndex = allTabs.firstIndex(of: selectedProfileTab) else { return }
        
        let previousIndex = currentIndex == 0 ? allTabs.count - 1 : currentIndex - 1
        selectedProfileTab = allTabs[previousIndex]
        
        // Refresh reply count when switching to replies tab
        if selectedProfileTab == .replies {
            Task {
                await viewModel.forceRefreshReplyCount()
                clearTabNumberCache() // Clear cache to update numbers
            }
        }
        // Sync playlists to database when switching to playlists tab
        if selectedProfileTab == .playlists {
            Task {
                await viewModel.syncPlaylistsToDatabase()
                clearTabNumberCache() // Clear cache to update numbers
            }
        }
    }
    
    private var scrollContent: some View {
        LazyVStack(spacing: 0) {
            // Clean profile header
            ProfileHeaderView(
                viewModel: viewModel,
                activeSheet: $activeSheet
            )

            Spacer().frame(height: 12)

            // Context buttons based on selected tab
            contextButtons

            // Interactive stats tab bar with numbers
            tabBar

            // Search bar for replies
            repliesSearchBar

            // Main content for selected tab
            mainContent
        }
    }
    
    private var mainScrollView: some View {
        ScrollView {
            scrollContent
        }
        .background(Color.clear) // Prevent gray overlay during refresh
        .refreshable {
            Task {
                // Clear tab number cache to ensure fresh numbers are displayed
                clearTabNumberCache()
                
                await SyncManager.shared.quickSync()
                // Force refresh all data
                await viewModel.forceRefreshAll()
                await viewModel.fetchUserFavorites()
                await viewModel.fetchReplyCount()
                await viewModel.syncPlaylistsToDatabase()
                await loadAllRatings()
            }
        }
        .padding(.bottom, 20)
    }
    
    private var mainVStack: some View {
        VStack(spacing: 0) {
            // Header with notification and settings buttons - aligned with profile pic
            headerButtons
            
            mainScrollView
        }
    }
    
    private var mainZStack: some View {
        ZStack {
            // Dynamic background
            Color(.systemBackground)
                .ignoresSafeArea()
            
            mainVStack
        }
        .navigationBarHidden(true)
        .padding(.top, -16) // Move content up more significantly
    }
    
    private var mainNavigationView: some View {
        NavigationView {
            mainZStack
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
    
    private var onAppearModifier: some View {
        mainNavigationView
            .onAppear {
                Task {

                    
                    // Clear any stale deep link state to prevent random reviews from appearing
                    DeepLinkService.shared.clearPendingNavigation()
                    
                    // Mark current user's profile as viewed for new music indicator
                    if let currentUserId = authViewModel.user?.id {
                        NewMusicIndicatorService.shared.markProfileAsViewed(for: currentUserId)
                    }
                    
                    // Only perform a full fetch if we don't already have profile data
                    if viewModel.user == nil {

                        await viewModel.fetchData()
                    } else {

                        // Perform a lightweight background refresh without clearing UI
                        await viewModel.refreshBackground()
                    }

                    await loadAllRatings()
                    // Fetch notifications for badge count
                    await notificationService.fetchNotifications()
                    // Light sync to keep data fresh (guarded inside SyncManager)
                    if SyncManager.shared.needsSync {
                        await SyncManager.shared.quickSync()
                    }
                    
                    // Clear tab number cache to ensure fresh numbers are displayed
                    clearTabNumberCache()


                    
                    // Only adjust selected tab once during initialization to prevent glitching
                    if !hasInitializedTabs {
                        // Initialize tabs only once
                        if !availableTabs.contains(selectedProfileTab) {

                            selectedProfileTab = availableTabs.first ?? .reviews
                        }
                        hasInitializedTabs = true

                    }
                    

                }
            }
    }
    
    private var sheetModifiers: some View {
        onAppearModifier
            .sheet(item: $activeSheet) { sheet in
                ProfileSheetManager(sheet: sheet,
                                    viewModel: viewModel,
                                    songRatings: $songRatings,
                                    albumRatings: $albumRatings,
                                    artistRatings: $artistRatings,
                                    selectedSong: $selectedSong,
                                    selectedAlbum: $selectedAlbum,
                                    selectedArtist: $selectedArtist)
                    .environmentObject(authViewModel)
            }
            .sheet(isPresented: $showPlaylistSelector) {
                PlaylistSelectorSheet(
                    allPlaylists: viewModel.playlists,
                    selectedIds: Set(UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds") ?? []),
                    onDone: { newSelection in
                        UserDefaults.standard.set(Array(newSelection), forKey: "selectedPlaylistIds")
                        // Post notification to refresh playlists view
                        NotificationCenter.default.post(name: NSNotification.Name("PlaylistsUpdated"), object: nil)
                        
                        // Sync to database for friends to see
                        Task {
                            if let userId = AuthService.shared.session?.user.id {
                                do {
                                    try await UserPlaylistService.shared.syncUserPlaylistsFromUserDefaults(for: userId.uuidString)
                                } catch {
                                }
                            }
                        }
                        
                        showPlaylistSelector = false
                    },
                    onCancel: { showPlaylistSelector = false }
                )
            }
    }
    
    private var onChangeModifiers: some View {
        sheetModifiers
            .onChange(of: showPlaylistSelector) { _, isPresented in
                // When playlist selector is dismissed, refresh the view model to update playlists
                if !isPresented {
                    Task {
                        await viewModel.fetchPlaylists()
                    }
                }
            }
    }
    
    private var fullScreenCoverModifiers: some View {
        onChangeModifiers
            .fullScreenCover(isPresented: $showSongReviews, onDismiss: {
                if let song = pendingSongForDetail {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        selectedSongForDetail = song
                        pendingSongForDetail = nil
                    }
                }
                startingSong = nil
            }) {
                NavigationView {
                    if let song = startingSong {
                        SimpleReviewFeed.userSongReviews(
                            userId: authViewModel.user?.id ?? "",
                            startingWith: song,
                            title: "My Song Reviews",
                            onReviewTapped: { review, profile in handleReviewTap(review: review) },
                            onAlbumArtTapped: { favorite in
                                if favorite.itemType == "song", let song = favorite.toSong() {
                                    pendingSongForDetail = song
                                    showSongReviews = false
                                }
                            }
                        )
                    } else {
                        SimpleReviewFeed.userSongReviews(
                            userId: authViewModel.user?.id ?? "",
                            title: "My Song Reviews",
                            onReviewTapped: { review, profile in handleReviewTap(review: review) },
                            onAlbumArtTapped: { favorite in
                                if favorite.itemType == "song", let song = favorite.toSong() {
                                    pendingSongForDetail = song
                                    showSongReviews = false
                                }
                            }
                        )
                    }
                }
            }
            .fullScreenCover(isPresented: $showAlbumReviews, onDismiss: {
                if let song = pendingSongForDetail {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        selectedSongForDetail = song
                        pendingSongForDetail = nil
                    }
                }
                startingAlbum = nil
            }) {
                NavigationView {
                    if let album = startingAlbum {
                        SimpleReviewFeed.userAlbumReviews(
                            userId: authViewModel.user?.id ?? "",
                            startingWith: album,
                            title: "My Album Reviews",
                            onReviewTapped: { review, profile in handleReviewTap(review: review) },
                            onAlbumArtTapped: { favorite in
                                if favorite.itemType == "song", let song = favorite.toSong() {
                                    pendingSongForDetail = song
                                    showAlbumReviews = false
                                }
                            }
                        )
                    } else {
                        SimpleReviewFeed.userAlbumReviews(
                            userId: authViewModel.user?.id ?? "",
                            title: "My Album Reviews",
                            onReviewTapped: { review, profile in handleReviewTap(review: review) },
                            onAlbumArtTapped: { favorite in
                                if favorite.itemType == "song", let song = favorite.toSong() {
                                    pendingSongForDetail = song
                                    showAlbumReviews = false
                                }
                            }
                        )
                    }
                }
            }
            .fullScreenCover(isPresented: $showArtistReviews, onDismiss: {
                if let song = pendingSongForDetail {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        selectedSongForDetail = song
                        pendingSongForDetail = nil
                    }
                }
                startingArtist = nil
            }) {
                NavigationView {
                    if let artist = startingArtist {
                        SimpleReviewFeed.userArtistReviews(
                            userId: authViewModel.user?.id ?? "",
                            startingWith: artist,
                            title: "My Artist Reviews",
                            onReviewTapped: { review, profile in handleReviewTap(review: review) },
                            onAlbumArtTapped: { favorite in
                                if favorite.itemType == "song", let song = favorite.toSong() {
                                    pendingSongForDetail = song
                                    showArtistReviews = false
                                }
                            }
                        )
                    } else {
                        SimpleReviewFeed.userArtistReviews(
                            userId: authViewModel.user?.id ?? "",
                            title: "My Artist Reviews",
                            onReviewTapped: { review, profile in handleReviewTap(review: review) },
                            onAlbumArtTapped: { favorite in
                                if favorite.itemType == "song", let song = favorite.toSong() {
                                    pendingSongForDetail = song
                                    showArtistReviews = false
                                }
                            }
                        )
                    }
                }
            }
    }
    
    private var mediaDetailSheet: some View {
        fullScreenCoverModifiers
            .sheet(isPresented: $showMediaDetail) {
                if let mediaType = selectedMediaDetail {
                    NavigationView {
                        MediaDetailView(
                            mediaType: mediaType,
                            isOwner: true,
                            userFavorite: nil,
                            onDelete: {
                                // Handle delete based on media type
                                handleMediaDelete(mediaType: mediaType)
                            },
                            onUpdate: {
                                // Refresh the review feed
                                Task {
                                    await viewModel.fetchFavorites()
                                }
                            }
                        )
                        .environmentObject(authViewModel)
                    }
                }
            }
    }
    
    private var navigationLinkBackground: some View {
        mediaDetailSheet
            .background(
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
                .hidden()
            )
    }
    
    private var reviewDetailFullScreenCover: some View {
        navigationLinkBackground
            // Present full-screen ReviewDetailView when a review card is tapped
            .fullScreenCover(item: $selectedReviewForDetail) { review in
                NavigationView {
                    ReviewDetailView(favorite: review, profile: review.user, targetCommentId: nil)
                        .environmentObject(authViewModel)
                }
            }
            // Present full-screen DiscoveryDetailView when a discovery card is tapped
            .fullScreenCover(item: $activeDiscoveryForDetail) { discovery in
                NavigationView {
                    DiscoveryDetailView(discovery: discovery, profile: discovery.user, targetCommentId: nil)
                        .environmentObject(authViewModel)
                }
            }
            // Present FollowListView for followers/following
            .fullScreenCover(isPresented: $showFollowers) {
                FollowListView(profiles: viewModel.followers, listType: .followers)
                    .environmentObject(authViewModel)
            }
            .fullScreenCover(isPresented: $showFollowing) {
                FollowListView(profiles: viewModel.following, listType: .following)
                    .environmentObject(authViewModel)
            }
            // Removed deep link listeners to prevent conflicts with ContentView navigation
            // Handle replies tab navigation state
            .onChange(of: repliesNavigationState) { newState in
                if let state = newState {
                    handleRepliesNavigation(state)
                }
            }
            // Listen for clear review state notification
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ClearReviewState"))) { _ in
                selectedReviewForDetail = nil
                activeDiscoveryForDetail = nil
            }
            // Refresh reviews tab when a review is deleted anywhere in the app
            .onReceive(NotificationCenter.default.publisher(for: .reviewDeleted)) { _ in
                Task {
                    await viewModel.forceRefreshUserFavorites()
                }
            }
    }
    
    var body: some View {
        reviewDetailFullScreenCover
    }
    
    // MARK: - Replies Navigation Handler
    private func handleRepliesNavigation(_ state: RepliesNavigationState) {
        Task {
            switch state {
            case .review(let reviewId):
                // Fallback to async fetch since we're using direct bindings for faster navigation
                if let review = await viewModel.fetchReview(byId: reviewId) {
                    await MainActor.run {
                        self.selectedReviewForDetail = review
                        self.repliesNavigationState = nil // Clear the navigation state
                    }
                }
            case .discovery(let discoveryId):
                // Fallback to async fetch since we're using direct bindings for faster navigation
                if let discoveryIdUUID = UUID(uuidString: discoveryId),
                   let discovery = try? await DiscoveryService.shared.fetchDiscoveryById(discoveryIdUUID) {
                    await MainActor.run {
                        self.activeDiscoveryForDetail = discovery
                        self.repliesNavigationState = nil // Clear the navigation state
                    }
                }
            case .comment(let commentId, let parentType):
                // For comments, we need to navigate to the parent content first
                switch parentType {
                case .review(let reviewId):
                    // Fallback to async fetch since we're using direct bindings for faster navigation
                    if let review = await viewModel.fetchReview(byId: reviewId) {
                        await MainActor.run {
                            self.selectedReviewForDetail = review
                            self.repliesNavigationState = nil // Clear the navigation state
                        }
                    }
                case .discovery(let discoveryId):
                    // Fallback to async fetch since we're using direct bindings for faster navigation
                    if let discoveryIdUUID = UUID(uuidString: discoveryId),
                       let discovery = try? await DiscoveryService.shared.fetchDiscoveryById(discoveryIdUUID) {
                        await MainActor.run {
                            self.activeDiscoveryForDetail = discovery
                            self.repliesNavigationState = nil // Clear the navigation state
                        }
                    }
                }
            }
        }
    }
}



// MARK: - Helper Functions
private func extractArtworkUrlFromMetadata(_ metadata: String?) -> String {
    guard let metadataString = metadata,
          let metadataData = metadataString.data(using: .utf8),
          let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] else {
        return ""
    }
    
    // Try multiple possible keys for artwork URL
    let possibleKeys = ["artworkUrl", "albumArtUrl", "artwork_url", "album_art_url", "imageUrl", "image_url"]
    
    for key in possibleKeys {
        if let url = metadata[key] as? String, !url.isEmpty {
            return url
        }
    }
    
    return ""
}

private func extractArtistArtworkUrlFromMetadata(_ metadata: String?) -> String {
    guard let metadataString = metadata,
          let metadataData = metadataString.data(using: .utf8),
          let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] else {
        return ""
    }
    
    // Try multiple possible keys for artist artwork URL
    let possibleKeys = ["artistArtUrl", "artworkUrl", "imageUrl", "image_url", "artwork_url"]
    
    for key in possibleKeys {
        if let url = metadata[key] as? String, !url.isEmpty {
            return url
        }
    }
    
    return ""
}

private func extractAlbumArtUrlFromMetadata(_ metadata: String?, itemType: String) -> String? {
    guard let metadataString = metadata,
          let metadataData = metadataString.data(using: .utf8),
          let json = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] else {
        return nil
    }
    
    if itemType == "song" {
        return json["albumArtUrl"] as? String
    } else if itemType == "album" {
        return json["albumArtUrl"] as? String ?? json["artworkUrl"] as? String
    }
    return nil
}

// MARK: - Unified Reviews View
struct UnifiedReviewsView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Binding var showReviewCreation: Bool
    
    @State private var showMediaDetail = false
    @State private var selectedMediaDetail: MediaDetailView.MediaType?
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedReviewForDetail: UserFavorite? = nil
    @State private var pendingSongForDetail: Song? = nil
    @State private var searchText = ""
    @State private var searchResults: [ReviewCreationModal.SearchResult] = []
    @State private var selectedItem: ReviewCreationModal.SearchResult?
    @State private var showReviewModal = false
    @State private var reviewToDelete: UserFavorite? = nil
    @State private var showDeleteAlert = false
    
    private var combinedReviews: [UserFavorite] {
        return viewModel.userFavorites
    }
    
    var body: some View {
        VStack(spacing: showReviewCreation ? 20 : 0) {

            
            // Search bar (shown when adding review)
            if showReviewCreation {
                VStack(spacing: 12) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        
                        TextField("Search for songs, albums, or artists...", text: $searchText)
                            .textFieldStyle(PlainTextFieldStyle())
                        
                        if !searchText.isEmpty {
                            Button(action: { searchText = "" }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.systemGray6))
                    )
                    .padding(.horizontal, 20)
                    
                    // Search results with count indicator
                    if !searchText.isEmpty && !searchResults.isEmpty {
                        // Results list
                        ScrollView {
                            LazyVStack(spacing: 8) {
                                ForEach(searchResults, id: \.id) { result in
                                    ProfileSearchResultRow(
                                        result: result,
                                        isSelected: selectedItem?.id == result.id
                                    ) {
                                        selectedItem = result
                                        searchText = result.title
                                        // Immediately show the modal after selection
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                            showReviewModal = true
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                        .frame(maxHeight: 200)
                    } else if !searchText.isEmpty && searchResults.isEmpty {
                        // No results found
                        HStack {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                            Text("No results found for '\(searchText)'")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            
            if combinedReviews.isEmpty {
                EmptyReviewsView()
            } else {
                // Grid Layout for Reviews (3 columns Instagram style)
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 0),
                    GridItem(.flexible(), spacing: 0),
                    GridItem(.flexible(), spacing: 0)
                ], spacing: 0) {
                    ForEach(combinedReviews) { review in
                        ReviewGridCard(review: review)
                            .environmentObject(authViewModel)
                            .onTapGesture {
                                handleReviewTap(review)
                            }
                            .onLongPressGesture {
                                reviewToDelete = review
                                showDeleteAlert = true
                            }
                    }
                }
            }
        }
        .onChange(of: searchText) { newValue in
            performSearch(query: newValue)
        }
        .alert("Delete Review", isPresented: $showDeleteAlert) {
            Button("Cancel", role: .cancel) {
                reviewToDelete = nil
            }
            Button("Delete", role: .destructive) {
                if let review = reviewToDelete {
                    Task {
                        await deleteReview(review)
                        await viewModel.forceRefreshUserFavorites()
                    }
                }
                reviewToDelete = nil
            }
        } message: {
            if let review = reviewToDelete {
                Text("Are you sure you want to delete your review of '\(review.title ?? "Unknown")'? This action cannot be undone.")
            }
        }
        .sheet(isPresented: $showReviewModal) {
            if let item = selectedItem {
                Group {
                    switch item {
                    case .song(let song):
                        UnifiedReviewView.create(
                            for: song,
                            isPresented: $showReviewModal,
                            onSuccess: {
                                Task {
                                    await viewModel.forceRefreshUserFavorites()
                                }
                                // Clear selection after successful submission
                                selectedItem = nil
                                searchText = ""
                                // Explicitly close the modal
                                showReviewModal = false
                            }
                        )
                    case .album(let album):
                        UnifiedReviewView.create(
                            for: album,
                            isPresented: $showReviewModal,
                            onSuccess: {
                                Task {
                                    await viewModel.forceRefreshUserFavorites()
                                }
                                // Clear selection after successful submission
                                selectedItem = nil
                                searchText = ""
                                // Explicitly close the modal
                                showReviewModal = false
                            }
                        )
                    case .artist(let artist):
                        UnifiedReviewView.create(
                            for: artist,
                            isPresented: $showReviewModal,
                            onSuccess: {
                                Task {
                                    await viewModel.forceRefreshUserFavorites()
                                }
                                // Clear selection after successful submission
                                selectedItem = nil
                                searchText = ""
                                // Explicitly close the modal
                                showReviewModal = false
                            }
                        )
                    }
                }
            }
        }
        .sheet(isPresented: $showMediaDetail) {
            if let mediaType = selectedMediaDetail {
                MediaDetailView(
                    mediaType: mediaType,
                    isOwner: true,
                    userFavorite: nil,
                    onDelete: {
                        // Handle delete based on media type
                        Task {
                            switch mediaType {
                            case .song(let song):
                                await viewModel.removeFavoriteSong(song)
                            case .album(let album):
                                await viewModel.removeFavoriteAlbum(album)
                            case .artist(let artist):
                                await viewModel.removeFavoriteArtist(artist)
                            }
                            showMediaDetail = false
                        }
                    }
                )
            }
        }
        .sheet(item: $selectedSongForDetail) { song in
            NewSongDetailView(song: song)
        }
        // Present ReviewDetailView full screen for selected review
        .fullScreenCover(item: $selectedReviewForDetail) { review in
            NavigationView {
                ReviewDetailView(favorite: review, profile: review.user, targetCommentId: nil)
                    .environmentObject(authViewModel)
            }
        }
    }
    
    private func handleReviewTap(_ review: UserFavorite) {
        // Navigate directly to ReviewDetailView
        selectedReviewForDetail = review
    }
    
    private func performSearch(query: String) {
        guard !query.isEmpty else {
            searchResults = []
            return
        }
        
        Task {
            do {
                // Search for all content types concurrently
                async let songsTask = viewModel.searchSongs(query: query)
                async let albumsTask = viewModel.searchAlbums(query: query)
                async let artistsTask = viewModel.searchArtists(query: query)
                
                let (songs, albums, artists) = try await (songsTask, albumsTask, artistsTask)
                
                await MainActor.run {
                    var results: [ReviewCreationModal.SearchResult] = []
                    
                    // Add songs (limit to 4 for better balance)
                    results.append(contentsOf: songs.prefix(4).map { ReviewCreationModal.SearchResult.song($0) })
                    
                    // Add albums (limit to 4 for better balance)
                    results.append(contentsOf: albums.prefix(4).map { ReviewCreationModal.SearchResult.album($0) })
                    
                    // Add artists (limit to 2 to avoid overwhelming results)
                    results.append(contentsOf: artists.prefix(2).map { ReviewCreationModal.SearchResult.artist($0) })
                    
                    // Sort results by relevance (songs first, then albums, then artists)
                    self.searchResults = results.sorted { first, second in
                        let firstPriority = priority(for: first)
                        let secondPriority = priority(for: second)
                        return firstPriority < secondPriority
                    }
                }
            } catch {
                await MainActor.run {
                    self.searchResults = []
                }
            }
        }
    }
    
    // Helper function to determine search result priority for sorting
    private func priority(for result: ReviewCreationModal.SearchResult) -> Int {
        switch result {
        case .song: return 1      // Songs get highest priority
        case .album: return 2     // Albums get medium priority
        case .artist: return 3    // Artists get lowest priority
        }
    }
    
    private func deleteReview(_ review: UserFavorite) async {
        do {
            switch review.itemType {
            case "song":
                if let song = review.toSong() {
                    await viewModel.removeFavoriteSong(song)
                }
            case "album":
                if let album = review.toAlbum() {
                    await viewModel.removeFavoriteAlbum(album)
                }
            case "artist":
                if let artistName = review.title {
                    await viewModel.removeFavoriteArtist(artistName)
                }
            default:
                break
            }
            
            // Refresh the user favorites after deletion
            await viewModel.fetchUserFavorites()
        } catch {
        }
    }
}

struct ReviewGridCard: View {
    let review: UserFavorite
    @EnvironmentObject var authViewModel: AuthViewModel
    
    // State for artist artwork
    @State private var artistArtworkUrl: String = ""
    
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            artworkSection
            contentSection
        }
        // Ensure square tiles with full-bleed artwork
        .aspectRatio(1, contentMode: .fit)
        .clipped()
    }
    
    private var artworkSection: some View {
        return ZStack(alignment: .topTrailing) {
            // Main artwork with proper handling for different item types
            Group {
                switch review.itemType {
                case "song":
                    if let song = review.toSong() {
                        MusicArtworkView(song: song)
                            .aspectRatio(1, contentMode: .fill)
                            .clipped()
                    } else {
                        placeholderView
                    }
                case "album":
                    if let album = review.toAlbum() {
                        let albumSong = Song(
                            id: UUID(),
                            title: album.title,
                            artist: album.artist,
                            album: album.title,
                            albumArtUrl: album.artworkUrl,
                            duration: 0,
                            genre: nil,
                            releaseDate: nil,
                            createdAt: Date(),
                            spotifyId: nil,
                            appleMusicId: nil,
                            previewUrl: nil,
                            externalUrls: nil,
                            playedAt: nil,
                            isrc: nil
                        )
                        MusicArtworkView(song: albumSong)
                            .aspectRatio(1, contentMode: .fill)
                            .clipped()
                    } else {
                        placeholderView
                    }
                case "artist":
                    let artistName = review.artist ?? review.title ?? review.itemId
                    ArtistArtworkView(artistName: artistName, artworkUrl: artistArtworkUrl.isEmpty ? extractArtistArtworkUrlFromMetadata(review.itemMetadata) : artistArtworkUrl)
                        .onAppear {
                            // First try metadata, then fall back to API if needed
                            let metadataUrl = extractArtistArtworkUrlFromMetadata(review.itemMetadata)
                            if !metadataUrl.isEmpty {
                                self.artistArtworkUrl = metadataUrl
                            } else if artistArtworkUrl.isEmpty {
                                Task {
                                    let url = await ArtistArtworkService.shared.getArtworkUrl(for: artistName)
                                    await MainActor.run { 
                                        self.artistArtworkUrl = url 
                                    }
                                }
                            }
                        }
                        .aspectRatio(1, contentMode: .fill)
                        .clipped()
                default:
                    placeholderView
                }
            }
            
            // Star rating in top-right corner - pill-shaped badge
            if let rating = review.rating, rating > 0 {
                HStack(spacing: 3) {
                    Text(formatRating(rating))
                        .appTextStyle(.footnote)
                        .foregroundColor(.white)
                    Image(systemName: "star.fill")
                        .appTextStyle(.footnote)
                        .foregroundColor(Color(hex: "#FFD700"))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(Color.black.opacity(0.5))
                        .shadow(color: .black.opacity(0.2), radius: 2, x: 0, y: 1)
                )
                .padding(.top, 8)
                .padding(.trailing, 8)
            }
        }
    }
    
    private var placeholderView: some View {
        Rectangle()
            .fill(Color(.systemGray5))
            .aspectRatio(1, contentMode: .fill)
            .overlay(
                Image(systemName: getPlaceholderIcon())
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
            )
    }
    
    private func getPlaceholderIcon() -> String {
        switch review.itemType {
        case "song":
            return "music.note"
        case "album":
            return "rectangle.stack"
        case "artist":
            return "person.circle"
        default:
            return "music.note"
        }
    }
    
    private var contentSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            
            // Title and Artist at bottom - enhanced text visibility
            VStack(alignment: .leading, spacing: 2) {
                Text(contentTitle)
                    .appTextStyle(.caption)
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.8), radius: 4, x: 0, y: 2)
                    .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
                
                if let subtitle = contentSubtitle {
                    Text(subtitle)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                        .lineLimit(1)
                        .shadow(color: .black.opacity(0.8), radius: 4, x: 0, y: 2)
                        .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
        }
    }
    
    private var contentTitle: String {
        review.title ?? "Unknown"
    }
    
    private var contentSubtitle: String? {
        switch review.itemType {
        case "song":
            return review.artist ?? "Unknown Artist"
        case "album":
            return review.artist ?? "Unknown Artist"
        case "artist":
            return nil // Don't show subtitle for artists to avoid duplication
        default:
            return review.artist
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}

struct EmptyReviewsView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "star.circle")
                .appTextStyle(.display)
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text("No Reviews Yet")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("Start reviewing your favorite music to see them here")
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

// MARK: - Review Card Component
struct ReviewCard: View {
    let review: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 12) {
                // Album Art
                let albumArtUrl = extractAlbumArtUrlFromMetadata(review.itemMetadata, itemType: review.itemType)
                AsyncImage(url: URL(string: albumArtUrl ?? "")) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color(hex: "#F2F2F7"))
                        .overlay(
                            Image(systemName: review.itemType == "song" ? "music.note" : "square.stack")
                                .font(.system(size: 24))
                                .foregroundColor(Color(hex: "#8E8E93"))
                        )
                }
                .frame(width: .infinity, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                // Title and Artist
                VStack(alignment: .leading, spacing: 0) {
                    Text(review.title ?? "Unknown")
                        .appTextStyle(.body)
                        .foregroundColor(Color(hex: "#007AFF"))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    
                    Text(review.artist ?? "Unknown Artist")
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    // Type indicator
                    HStack {
                        Image(systemName: review.itemType == "song" ? "music.note" : "square.stack")
                            .appTextStyle(.caption)
                            .foregroundColor(Color(hex: "#007AFF"))
                        Text(review.itemType == "song" ? "Song" : "Album")
                            .appTextStyle(.caption)
                            .foregroundColor(Color(hex: "#007AFF"))
                        Spacer()
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Profile Search Result Row
struct ProfileSearchResultRow: View {
    let result: ReviewCreationModal.SearchResult
    let isSelected: Bool
    let onTap: () -> Void
    
    @State private var isPressed = false
    
    var body: some View {
        Button(action: {
            isPressed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                onTap()
                isPressed = false
            }
        }) {
            HStack(spacing: 12) {
                // Artwork (simplified without type badge)
                AsyncImage(url: URL(string: result.artworkUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: iconName)
                                .font(.system(size: 20))
                                .foregroundColor(.gray)
                        )
                }
                .frame(width: 50, height: 50)
                .cornerRadius(8)
                
                // Content info with clean layout
                VStack(alignment: .leading, spacing: 4) {
                    // Title
                    Text(result.title)
                        .appTextStyle(.body)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    // Subtitle (artist/album name)
                    Text(result.subtitle)
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    // Media type label below
                    Text(mediaTypeLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.blue)
                        .lineLimit(1)
                }
                
                Spacer()
                
                // Selection indicator
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.green)
                } else {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 20))
                        .foregroundColor(.blue)
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSelected ? Color.green.opacity(0.1) : Color(.systemGray6))
            )
            .contentShape(Rectangle())
        }
        .scaleEffect(isPressed ? 0.95 : 1.0)
        .animation(.easeInOut(duration: 0.1), value: isPressed)
        .buttonStyle(PlainButtonStyle())
    }
    
    // MARK: - Computed Properties
    
    private var iconName: String {
        switch result {
        case .song: return "music.note"
        case .album: return "opticaldisc"
        case .artist: return "person.fill"
        }
    }
    
    private var mediaTypeLabel: String {
        switch result {
        case .song: return "Song"
        case .album: return "Album"
        case .artist: return "Artist"
        }
    }
}

// MARK: - ProfileView Extension
private extension ProfileView {
    var isCurrentUser: Bool {
        return authViewModel.user?.id == viewModel.user?.id
    }
    
    func clearTabNumberCache() {
        cachedTabNumbers.removeAll()
    }
    
    func loadAllRatings() async {
        await loadSongRatings()
        await loadAlbumRatings()
        await loadArtistRatings()
    }
    
    func loadSongRatings() async {
        var ratings: [UUID: Double] = [:]
        
        for song in viewModel.favoriteSongs {
            if let rating = await UnifiedReviewService.shared.getRating(for: song) {
                ratings[song.id] = rating
            }
        }
        
        await MainActor.run {
            self.songRatings = ratings
        }
    }
    
    func loadAlbumRatings() async {
        var ratings: [String: Double] = [:]
        
        for album in viewModel.favoriteAlbums {
            if let rating = await UnifiedReviewService.shared.getRating(for: album) {
                ratings[album.id.uuidString] = rating
            }
        }
        
        await MainActor.run {
            self.albumRatings = ratings
        }
    }
    
    func loadArtistRatings() async {
        var ratings: [String: Double] = [:]
        
        for artist in viewModel.favoriteArtists {
            if let rating = await UnifiedReviewService.shared.getRating(for: artist) {
                ratings[artist] = rating
            }
        }
        
        await MainActor.run {
            self.artistRatings = ratings
        }
    }
    
    func addSongToFavorites(_ song: Song) {
        Task {
            await viewModel.addFavoriteSong(song)
        }
        viewModel.songSearchText = ""
        viewModel.debouncedSongResults = []
    }
    
    func removeSongFromFavorites(_ song: Song) {
        Task {
            await viewModel.removeFavoriteSong(song)
        }
    }
    
    func removeAlbumFromFavorites(_ album: Album) {
        Task {
            await viewModel.removeFavoriteAlbum(album)
        }
    }
    
    func removeArtistFromFavorites(_ artist: String) {
        Task {
            await viewModel.removeFavoriteArtist(artist)
        }
    }
    
    // Add search functions and add-to-favorites for albums and artists
    func addAlbumToFavorites(_ album: Album) {
        Task {
            await viewModel.addFavoriteAlbum(album)
        }
        viewModel.albumSearchText = ""
        viewModel.debouncedAlbumResults = []
    }
    
    func addArtistToFavorites(_ artist: String) {
        Task {
            await viewModel.addFavoriteArtist(artist)
        }
        viewModel.artistSearchText = ""
        viewModel.debouncedArtistResults = []
    }
    
    // MARK: - Review Feed Navigation
    func handleReviewTap(review: UserFavorite) {
        // Navigate directly to ReviewDetailView
        selectedReviewForDetail = review
    }
    
    func handleMediaDelete(mediaType: MediaDetailView.MediaType) {
        Task {
            switch mediaType {
            case .song(let song):
                await viewModel.removeFavoriteSong(song)
            case .album(let album):
                await viewModel.removeFavoriteAlbum(album)
            case .artist(let artist):
                await viewModel.removeFavoriteArtist(artist)
            }
            showMediaDetail = false
        }
    }
    
    func convertUserFavoriteToMediaType(_ favorite: UserFavorite) -> MediaDetailView.MediaType? {
        switch favorite.itemType {
        case "song":
            if let song = favorite.toSong() {
                return .song(song)
            }
        case "album":
            if let album = favorite.toAlbum() {
                return .album(album)
            }
        case "artist":
            if let artistName = favorite.title {
                return .artist(artistName)
            }
        default:
            break
        }
        return nil
    }
}

#Preview {
    ProfileView(homeViewModel: HomeViewModel())
        .environmentObject(AuthViewModel())
        .environmentObject(MusicPlatformAuthViewModel())
} 

// MARK: - Followers Following View
struct FollowersFollowingView: View {
    @ObservedObject var viewModel: ProfileViewModel
    let type: FollowType
    let searchText: String
    @State private var selectedProfileForNavigation: UUID? = nil
    
    enum FollowType {
        case followers
        case following
        
        var title: String {
            switch self {
            case .followers: return "Followers"
            case .following: return "Following"
            }
        }
    }
    
    private var data: [Profile] {
        let baseData: [Profile]
        switch type {
        case .followers: baseData = viewModel.followers
        case .following: baseData = viewModel.following
        }
        
        // Filter by search text if provided
        if searchText.isEmpty {
            return baseData
        } else {
            return baseData.filter { profile in
                let displayName = profile.display_name ?? ""
                let username = profile.username ?? ""
                let bio = profile.bio ?? ""
                
                return displayName.localizedCaseInsensitiveContains(searchText) ||
                       username.localizedCaseInsensitiveContains(searchText) ||
                       bio.localizedCaseInsensitiveContains(searchText)
            }
        }
    }
    
    var body: some View {
        VStack(spacing: 20) {
            // Items List
            if data.isEmpty {
                EmptyFollowersFollowingView(type: type, isSearching: !searchText.isEmpty)
                    .padding(.horizontal, 20)
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(Array(data.prefix(5).enumerated()), id: \.element.id) { index, item in
                        TopFollowersRow(profile: item, selectedProfileForNavigation: $selectedProfileForNavigation)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .onAppear {
            Task {
                await viewModel.fetchFollowerInfo()
            }
        }
        .fullScreenCover(item: $selectedProfileForNavigation) { profileId in
            UserProfileView(userID: profileId, showCustomNavBar: true)
        }
    }
}



struct TopFollowersRow: View {
    let profile: Profile
    @Binding var selectedProfileForNavigation: UUID?
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isLoadingRelationship = false
    
    var body: some View {
        Button(action: {
            selectedProfileForNavigation = UUID(uuidString: profile.id) ?? UUID()
        }) {
            HStack(spacing: 12) {
                // Profile Avatar
                ProfileAvatar(avatarUrl: profile.avatar_url, size: 50)
                    .cornerRadius(25)
                
                // Profile Info
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.display_name ?? profile.username ?? "Unknown")
                        .appTextStyle(.body)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    if let bio = profile.bio, !bio.isEmpty {
                        Text(bio)
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    } else if let username = profile.username {
                        Text(username)
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                
                Spacer()
                
                // Follow/Unfollow Button
                relationshipButton
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .buttonStyle(PlainButtonStyle())
        .onAppear {
            Task {
                await loadRelationshipStatus()
            }
        }
    }
    
    @ViewBuilder
    private var relationshipButton: some View {
        if isLoadingRelationship {
            ProgressView()
                .scaleEffect(0.8)
                .frame(width: 88, height: 32)
        } else {
            switch relationshipStatus {
            case .following:
                Button(action: { 
                    Task { await unfollowUser() }
                }) {
                    Text("Following")
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .frame(width: 88, height: 32)
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                }
                
            case .notFollowing:
                Button(action: { 
                    Task { await followUser() }
                }) {
                    Text("Follow")
                        .appTextStyle(.secondary)
                        .foregroundColor(.white)
                        .frame(width: 88, height: 32)
                        .background(Color.blue)
                        .cornerRadius(8)
                }
                
            case .pending:
                Button(action: {}) {
                    Text("Requested")
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .frame(width: 88, height: 32)
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                }
                .disabled(true)
                
            case .isSelf:
                EmptyView()
                
            case .hasPendingRequest:
                Button(action: {}) {
                    Text("Requested")
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .frame(width: 88, height: 32)
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                }
                .disabled(true)
            }
        }
    }
    
    private func loadRelationshipStatus() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        // Loading relationship status
        
        do {
            let status = try await RelationshipService.shared.getRelationshipStatus(for: userId)
            await MainActor.run {
                self.relationshipStatus = status
                // Successfully loaded relationship status
            }
        } catch {
            // Error loading relationship status
        }
    }
    
    private func followUser() async {
        guard let userId = UUID(uuidString: profile.id) else { 
            return 
        }
        
        // Attempting to follow user
        isLoadingRelationship = true
        
        do {
            try await RelationshipService.shared.follow(userId: userId)
            
            // The relationship status will be determined by the RelationshipService based on target user's privacy
            // We need to fetch the actual relationship status after the follow
            let newStatus = try await RelationshipService.shared.getRelationshipStatus(for: userId)
            
            await MainActor.run {
                self.relationshipStatus = newStatus
                self.isLoadingRelationship = false
                // Successfully followed user
            }
        } catch {
            await MainActor.run {
                self.isLoadingRelationship = false
                // Error following user
            }
        }
    }
    
    private func unfollowUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        // Attempting to unfollow user
        isLoadingRelationship = true
        
        do {
            try await RelationshipService.shared.unfollow(userId: userId)
            await MainActor.run {
                self.relationshipStatus = .notFollowing
                self.isLoadingRelationship = false
                // Successfully unfollowed user
            }
        } catch {
            await MainActor.run {
                self.isLoadingRelationship = false
                // Error unfollowing user
            }
        }
    }
}

struct SearchResultsView: View {
    @ObservedObject var viewModel: ProfileViewModel
    let type: FollowersFollowingView.FollowType
    let searchText: String
    @State private var selectedProfileForNavigation: UUID? = nil
    
    private var filteredData: [Profile] {
        let baseData: [Profile]
        switch type {
        case .followers: baseData = viewModel.followers
        case .following: baseData = viewModel.following
        }
        
        return baseData.filter { profile in
            let displayName = profile.display_name ?? ""
            let username = profile.username ?? ""
            let bio = profile.bio ?? ""
            
            return displayName.localizedCaseInsensitiveContains(searchText) ||
                   username.localizedCaseInsensitiveContains(searchText) ||
                   bio.localizedCaseInsensitiveContains(searchText)
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            if filteredData.isEmpty {
                // No results found
                VStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 24, weight: .light))
                        .foregroundColor(.secondary)
                    
                    Text("No results found")
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .padding(.horizontal, 20)
            } else {
                // Search results list
                LazyVStack(spacing: 8) {
                    ForEach(filteredData, id: \.id) { profile in
                        TopFollowersRow(profile: profile, selectedProfileForNavigation: $selectedProfileForNavigation)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 4, x: 0, y: 2)
        )
        .padding(.horizontal, 20)
        .fullScreenCover(item: $selectedProfileForNavigation) { profileId in
            UserProfileView(userID: profileId, showCustomNavBar: true)
        }
    }
}

struct RecentlyPlayedView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedSong: Song? = nil
    @State private var showActionDialog = false
    @State private var showReviewModal = false
    @State private var showDiscoverySheet = false
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(.systemBackground).ignoresSafeArea(edges: .top)
                
                VStack(spacing: 0) {
                    // Header
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Recently Listened")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                        
                        Text("Your latest music activity")
                            .appTextStyle(.body)
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 20)
                    
                    // Content
                    if viewModel.listeningHistory.isEmpty {
                        emptyStateView
                    } else {
                        recentlyPlayedList
                    }
                }
            }
            .navigationBarHidden(true)
        }
        .fullScreenCover(item: $selectedSongForDetail) { song in
            NavigationView {
                NewSongDetailView(song: song)
                    .environmentObject(authViewModel)
            }
        }
        .sheet(isPresented: $showDiscoverySheet) {
            if let song = selectedSong {
                ShareDiscoverySheet(song: song) {
                    showDiscoverySheet = false
                }
            }
        }
        .sheet(isPresented: $showReviewModal) {
            if let song = selectedSong {
                UnifiedReviewView.create(
                    for: song,
                    isPresented: $showReviewModal,
                    onSuccess: {
                        // Refresh data after review is added
                        Task {
                            await viewModel.fetchListeningHistory()
                        }
                    }
                )
            }
        }
        .confirmationDialog("What would you like to do?", isPresented: $showActionDialog, titleVisibility: .visible) {
            Button("Review Song") {
                showReviewModal = true
            }
            Button("Add to Discovery") {
                showDiscoverySheet = true
            }
            Button("Cancel", role: .cancel) { }
        }
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 24) {
            Image(systemName: "music.note.list")
                .appTextStyle(.display)
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text("No recent activity")
                    .appTextStyle(.headline)
                    .foregroundColor(.primary)
                
                Text("Start listening to music to see your recent activity here")
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
    
    private var recentlyPlayedList: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(uniqueRecentHistory(from: viewModel.listeningHistory, limit: 30)) { entry in
                    if let song = entry.song {
                        recentlyPlayedRow(song: song, timestamp: entry.timestamp)
                            .padding(.horizontal, 20)
                    }
                }
            }
            .padding(.vertical, 20)
        }
        .refreshable {
            await viewModel.fetchListeningHistory()
        }
    }
    
    private func recentlyPlayedRow(song: Song, timestamp: Date) -> some View {
        HStack(spacing: 16) {
            // Song artwork
            MusicArtworkView(song: song)
                .frame(width: 56, height: 56)
                .cornerRadius(12)
            
            // Song info
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(song.artist)
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                HStack(spacing: 8) {
                    Text(formatTimestamp(timestamp))
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                    
                    Spacer()
                }
            }
            
            Spacer()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
        .contentShape(Rectangle())
    }
    
    private func formatTimestamp(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    private func sourceDisplayName(_ source: String) -> String {
        switch source.lowercased() {
        case "apple_music": return "Apple Music"
        case "spotify": return "Spotify"
        default: return source.capitalized
        }
    }
}

struct EmptyFollowersFollowingView: View {
    let type: FollowersFollowingView.FollowType
    let isSearching: Bool
    
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: isSearching ? "magnifyingglass" : (type == .followers ? "person.2" : "person.2.fill"))
                .font(.system(size: 24, weight: .light))
                .foregroundColor(.secondary)
            
            Text(isSearching ? "No results found" : "No \(type.title.lowercased()) yet")
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}

// MARK: - Replies View
struct RepliesView: View {
    @ObservedObject var viewModel: ProfileViewModel
    let searchText: String
    @Binding var navigationState: ProfileView.RepliesNavigationState?
    @Binding var selectedReviewForDetail: UserFavorite?
    @Binding var activeDiscoveryForDetail: Discovery?
    @State private var replies: [Codable] = []
    @State private var reposts: [Repost] = []
    @State private var reviews: [UserFavorite] = []
    @State private var discoveries: [Discovery] = []
    @State private var isLoading = false
    @State private var hasMoreData = true
    @State private var currentPage = 0
    
    private let pageSize = 20
    
    private var allItems: [Codable] {
        var items: [Codable] = []
        items.append(contentsOf: reposts)
        items.append(contentsOf: replies)
        items.append(contentsOf: reviews)
        items.append(contentsOf: discoveries)
        return items.sorted { getCreationDate(for: $0) > getCreationDate(for: $1) }
    }
    
    private var filteredItems: [Codable] {
        if searchText.isEmpty {
            return allItems
        } else {
            return allItems.filter { matchesSearch($0) }
        }
    }
    
    var body: some View {
        VStack(spacing: 20) {
            if isLoading && replies.isEmpty {
                ProgressView()
                    .padding(.top, 20)
            } else if filteredItems.isEmpty {
                EmptyRepliesView()
                    .padding(.horizontal, 20)
            } else {
                repliesContent
            }
        }
        .onAppear {
            if replies.isEmpty && reposts.isEmpty && reviews.isEmpty && discoveries.isEmpty {
                loadReplies()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .repostCreated)) { _ in
            Task {
                await refreshReposts()
            }
        }
    }
    
    @ViewBuilder
    private var repliesContent: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(filteredItems.enumerated()), id: \.offset) { index, item in
                replyItemView(for: item, at: index)
                
                if index < filteredItems.count - 1 {
                    Divider()
                        .padding(.horizontal, 32)
                        .padding(.vertical, 4)
                }
            }
            
            if hasMoreData && !isLoading && searchText.isEmpty {
                Button(action: loadMoreReplies) {
                    Text("Load More")
                        .appTextStyle(.secondary)
                        .foregroundColor(.blue)
                        .padding(.vertical, 12)
                }
                .padding(.horizontal, 16)
            }
            
            if isLoading {
                ProgressView()
                    .padding(.vertical, 12)
            }
        }
    }
    
    @ViewBuilder
    private func replyItemView(for item: Codable, at index: Int) -> some View {
        VStack(spacing: 0) {
            if let repost = item as? Repost {
                repostView(repost)
            } else if let review = item as? UserFavorite {
                reviewView(review)
            } else if let discovery = item as? Discovery {
                discoveryView(discovery)
            } else {
                commentView(item, at: index)
            }
        }
    }
    
    @ViewBuilder
    private func repostView(_ repost: Repost) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let reposter = repost.user {
                RepostHeader(reposter: reposter)
            }
            repostContentView(repost)
        }
        .padding(.horizontal, 16)
    }
    
    @ViewBuilder
    private func repostContentView(_ repost: Repost) -> some View {
        switch repost.contentType {
        case .review:
            if let review = repost.content, let origProfile = review.user {
                FeedReviewCard(
                    favorite: review,
                    profile: origProfile,
                    showShadow: false,
                    showBackground: false,
                    onUserTapped: {
                        // Navigate to user profile
                        if let userId = UUID(uuidString: origProfile.id) {
                            DeepLinkService.shared.activeProfileID = userId
                            DeepLinkService.shared.shouldNavigate = true
                        }
                    },
                    onCardTapped: {
                        // Directly set the review detail for instant navigation
                        selectedReviewForDetail = review
                    },
                    onAlbumArtTapped: {
                        // Directly set the review detail for instant navigation
                        selectedReviewForDetail = review
                    },
                    onCommentTapped: {
                        // Directly set the review detail for instant navigation
                        selectedReviewForDetail = review
                    }
                )
            }
        case .discovery:
            if let disc = repost.discovery, let origProfile = disc.user {
                FeedDiscoveryCompactCard(
                    discovery: disc,
                    profile: origProfile,
                    showShadow: false,
                    showBackground: false,
                    onUserTapped: {
                        // Navigate to user profile
                        if let userId = UUID(uuidString: origProfile.id) {
                            DeepLinkService.shared.activeProfileID = userId
                            DeepLinkService.shared.shouldNavigate = true
                        }
                    },
                    onCardTapped: {
                        // Directly set the discovery detail for instant navigation
                        activeDiscoveryForDetail = disc
                    },
                    onAlbumArtTapped: {
                        // Directly set the discovery detail for instant navigation
                        activeDiscoveryForDetail = disc
                    }
                )
            }
        case .comment:
            if let comment = repost.comment {
                TwitterCommentRow(
                    parent: .review(id: comment.reviewId),
                    comment: comment,
                    onReply: { /* Handle reply if needed */ },
                    onDelete: {
                        Task {
                            await loadReplies()
                        }
                    },
                    navigateToParent: true,
                    avatarSize: 24
                )
            } else if let discoveryComment = repost.discoveryComment {
                let parentId = discoveryComment.discoveryId ?? ""
                TwitterCommentRow(
                    parent: .discovery(id: parentId),
                    comment: discoveryComment,
                    onReply: { /* Handle reply if needed */ },
                    onDelete: {
                        Task {
                            await loadReplies()
                        }
                    },
                    navigateToParent: true,
                    avatarSize: 24
                )
            }
        }
    }
    
    
    

    
    @ViewBuilder
    private func reviewView(_ review: UserFavorite) -> some View {
        FeedReviewCard(
            favorite: review, 
            profile: viewModel.user,
            showShadow: false,
            showBackground: false,
            onUserTapped: {
                // Navigate to user profile
                if let userId = UUID(uuidString: viewModel.user?.id ?? "") {
                    DeepLinkService.shared.activeProfileID = userId
                    DeepLinkService.shared.shouldNavigate = true
                }
            },
            onCardTapped: {
                // Directly set the review detail for instant navigation
                selectedReviewForDetail = review
            },
            onAlbumArtTapped: {
                // Directly set the review detail for instant navigation
                selectedReviewForDetail = review
            },
            onCommentTapped: {
                // Directly set the review detail for instant navigation
                selectedReviewForDetail = review
            }
        )
    }
    
    @ViewBuilder
    private func discoveryView(_ discovery: Discovery) -> some View {
        FeedDiscoveryCompactCard(
            discovery: discovery, 
            profile: viewModel.user,
            showShadow: false,
            showBackground: false,
            onUserTapped: {
                // Navigate to user profile
                if let userId = UUID(uuidString: viewModel.user?.id ?? "") {
                    DeepLinkService.shared.activeProfileID = userId
                    DeepLinkService.shared.shouldNavigate = true
                }
            },
            onCardTapped: {
                // Directly set the discovery detail for instant navigation
                activeDiscoveryForDetail = discovery
            },
            onAlbumArtTapped: {
                // Directly set the discovery detail for instant navigation
                activeDiscoveryForDetail = discovery
            }
        )
        .contentShape(Rectangle())
        .onTapGesture {
            // Directly set the discovery detail for instant navigation when tapping anywhere on the row
            activeDiscoveryForDetail = discovery
        }
    }
    
    @ViewBuilder
    private func commentView(_ item: Codable, at index: Int) -> some View {
        TwitterCommentRow(
            parent: getParentType(for: item),
            comment: item,
            onReply: { /* Handle reply if needed */ },
            onDelete: {
                Task {
                    await loadReplies()
                }
            },
            navigateToParent: true,
            avatarSize: 24
        )
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .padding(.top, index == 0 ? 16 : 0)
        .contentShape(Rectangle())
        .onTapGesture {
            // Navigate to the parent content when comment is tapped
            let parentType = getParentType(for: item)
            switch parentType {
            case .review(let reviewId):
                // Try to find the review in existing data for instant navigation
                if let existingReview = reviews.first(where: { $0.id.uuidString == reviewId }) {
                    selectedReviewForDetail = existingReview
                } else {
                    // Fallback to navigation state if not found
                    navigationState = .review(reviewId)
                }
            case .discovery(let discoveryId):
                // Try to find the discovery in existing data for instant navigation
                if let existingDiscovery = discoveries.first(where: { $0.id.uuidString == discoveryId }) {
                    activeDiscoveryForDetail = existingDiscovery
                } else {
                    // Fallback to navigation state if not found
                    navigationState = .discovery(discoveryId)
                }
            }
        }
    }
    
    // MARK: - Helper Functions
    
    private func getCreationDate(for item: Codable) -> Date {
        if let repost = item as? Repost {
            return repost.createdAt
        } else if let comment = item as? ReviewComment {
            return comment.createdAt
        } else if let discoveryComment = item as? DiscoveryComment {
            return discoveryComment.createdAt
        } else if let review = item as? UserFavorite {
            return review.createdAt
        } else if let discovery = item as? Discovery {
            return discovery.createdAt
        } else {
            return Date.distantPast
        }
    }
    
    private func matchesSearch(_ item: Codable) -> Bool {
        let searchLower = searchText.lowercased()
        let (content, authorName) = extractSearchableContent(from: item)
        return content.contains(searchLower) || authorName.contains(searchLower)
    }
    
    private func extractSearchableContent(from item: Codable) -> (content: String, authorName: String) {
        if let repost = item as? Repost {
            return extractContentFromRepost(repost)
        } else if let reviewComment = item as? ReviewComment {
            return extractContentFromReviewComment(reviewComment)
        } else if let discoveryComment = item as? DiscoveryComment {
            return extractContentFromDiscoveryComment(discoveryComment)
        } else if let review = item as? UserFavorite {
            return extractContentFromReview(review)
        } else if let discovery = item as? Discovery {
            return extractContentFromDiscovery(discovery)
        } else {
            return ("", "")
        }
    }
    
    private func extractContentFromRepost(_ repost: Repost) -> (content: String, authorName: String) {
        switch repost.contentType {
        case .review:
            let content = repost.content?.review?.lowercased() ?? ""
            return (content, "")
        case .discovery:
            let content = repost.discovery?.message?.lowercased() ?? ""
            return (content, "")
        case .comment:
            let content = (repost.comment?.content ?? repost.discoveryComment?.content ?? "").lowercased()
            return (content, "")
        }
    }
    
    private func extractContentFromReviewComment(_ comment: ReviewComment) -> (content: String, authorName: String) {
        let content = comment.content.lowercased()
        let authorName = (comment.author?.display_name ?? comment.author?.username ?? "").lowercased()
        return (content, authorName)
    }
    
    private func extractContentFromDiscoveryComment(_ comment: DiscoveryComment) -> (content: String, authorName: String) {
        let content = comment.content.lowercased()
        let authorName = (comment.author?.display_name ?? comment.author?.username ?? "").lowercased()
        return (content, authorName)
    }
    
    private func extractContentFromReview(_ review: UserFavorite) -> (content: String, authorName: String) {
        let content = (review.review ?? "").lowercased()
        let authorName = (viewModel.user?.displayName ?? viewModel.user?.username ?? "").lowercased()
        return (content, authorName)
    }
    
    private func extractContentFromDiscovery(_ discovery: Discovery) -> (content: String, authorName: String) {
        let content = (discovery.message ?? "").lowercased()
        let authorName = (viewModel.user?.displayName ?? viewModel.user?.username ?? "").lowercased()
        return (content, authorName)
    }

    private func getParentType(for item: Codable) -> TwitterCommentRow.ParentType {
        if let comment = item as? ReviewComment {
            return .review(id: comment.reviewId)
        } else if let comment = item as? DiscoveryComment {
            return .discovery(id: comment.discoveryId)
        }
        // Default to a sensible fallback
        return .review(id: "")
    }
    
    // MARK: - Data Loading
    
    private func loadReplies() {
        guard !isLoading else { return }
        isLoading = true
        
        Task {
            do {
                // Ensure user favorites are loaded first
                await viewModel.fetchUserFavorites()
                
                let fetchedItems = try await fetchPage(page: currentPage)
                await MainActor.run {
                    self.reposts.append(contentsOf: fetchedItems.reposts)
                    self.reviews.append(contentsOf: fetchedItems.reviews)
                    self.discoveries.append(contentsOf: fetchedItems.discoveries)
                    self.replies.append(contentsOf: fetchedItems.comments)
                    
                    self.currentPage += 1
                    self.hasMoreData = fetchedItems.hasMoreData
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                }
            }
        }
    }
    
    private func refreshReposts() async {
        if let userIdString = viewModel.user?.id, let userId = UUID(uuidString: userIdString) {
            let fetchedReposts = try? await RepostService.shared.getUserReposts(userId: userId, limit: 100, offset: 0)
            await MainActor.run {
                self.reposts = fetchedReposts ?? []
            }
        }
    }
    
    private func loadMoreReplies() {
        if hasMoreData {
            loadReplies()
        }
    }
    
    private func fetchPage(page: Int) async throws -> (comments: [Codable], reposts: [Repost], reviews: [UserFavorite], discoveries: [Discovery], hasMoreData: Bool) {
        guard let userIdString = viewModel.user?.id, let userId = UUID(uuidString: userIdString) else {
            throw NSError(domain: "RepliesView", code: 404, userInfo: [NSLocalizedDescriptionKey: "User not found"])
        }
        
        async let reviewCommentsTask = ReviewCommentService.shared.getAllUserComments(userId: userId, limit: pageSize, offset: page * pageSize)
        // Note: DiscoveryCommentService doesn't have getAllUserComments, using empty array for now
        let discoveryCommentsTask: [DiscoveryComment] = []
        async let repostsTask = RepostService.shared.getUserReposts(userId: userId, limit: pageSize, offset: page * pageSize)
        async let discoveriesTask = DiscoveryService.shared.fetchDiscoveriesForUser(userId: userId.uuidString)
        
        let (reviewComments, reposts) = try await (reviewCommentsTask, repostsTask)
        let discoveryComments = discoveryCommentsTask
        let discoveries = try await discoveriesTask
        
        // Fetch user favorites (reviews) - using viewModel's existing method
        let reviews = viewModel.userFavorites
        
        let hasMore = !reviewComments.isEmpty || !discoveryComments.isEmpty || !reposts.isEmpty || !reviews.isEmpty || !discoveries.isEmpty
        
        var combinedComments: [Codable] = []
        combinedComments.append(contentsOf: reviewComments)
        combinedComments.append(contentsOf: discoveryComments)
        
        return (combinedComments, reposts, reviews, discoveries, hasMore)
    }
}


struct EmptyRepliesView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "bubble.left.and.bubble.right")
                .appTextStyle(.display)
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text("No Replies Yet")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("Your replies to reviews and discoveries will appear here")
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

// MARK: - Dedupe Helper (file scope)
fileprivate func uniqueRecentHistory(from history: [ListeningHistory], limit: Int) -> [ListeningHistory] {
    var seenSongIds: Set<UUID> = []
    var unique: [ListeningHistory] = []
    for entry in history.sorted(by: { $0.timestamp > $1.timestamp }) {
        guard let song = entry.song else { continue }
        if !seenSongIds.contains(song.id) {
            unique.append(entry)
            seenSongIds.insert(song.id)
            if unique.count >= limit { break }
        }
    }
    return unique
}




