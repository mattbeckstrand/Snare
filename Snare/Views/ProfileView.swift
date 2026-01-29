import SwiftUI
import Combine
import Foundation
import PhotosUI

#if canImport(UIKit)
import UIKit
#endif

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
    
    // Computed property to filter available tabs based on listening history availability
    private var availableTabs: [ProfileTab] {
        // Consider listening history "loaded" if any of these are true:
        // - cached summary has listens > 0
        // - viewModel summaryListensCount > 0
        // - totalListeningHistoryCount > 0
        // - listeningHistory array non-empty
        let summary = getCachedProfileSummary()
        let hasListeningHistory =
            (summary?.listens ?? 0) > 0 ||
            viewModel.summaryListensCount > 0 ||
            viewModel.totalListeningHistoryCount > 0 ||
            !viewModel.listeningHistory.isEmpty
        // 3 tabs when no history (Reviews, Playlists, Replies); 4 when history exists
        return hasListeningHistory ? ProfileTab.allCases : [.reviews, .playlists, .replies]
    }
    
    @State private var selectedProfileTab: ProfileTab = .reviews
    @State private var hasInitializedTabs = false

    // MARK: - ActiveSheet Enum
    enum ActiveSheet: Identifiable {
        case musicHistory, editProfile, followRequests
        case favoriteSongs, favoriteAlbums, favoriteArtists, recentlyPlayed
        
        var id: Self { self }
    }
    
    // (RepliesNavigationState moved to Views/Profile/RepliesView.swift)
    
    // Helper: rolling 30-day listens count - use the same logic as ModernListeningHistoryView
    private var rollingListensCount: Int {
        // Use the total listening history count from the database for accuracy
        // Only return the count if listening history has been loaded
        return viewModel.totalListeningHistoryCount
    }
    // Helper: reviews count - use actual user favorites count
    private var reviewsCount: Int {
        let live = viewModel.userFavorites.count
        return live > 0 ? live : viewModel.cachedReviewCount
    }

    
    // Helper: tab number - smooth loading with cached values to prevent glitchy behavior
    private func tabNumber(for tab: ProfileTab) -> String {
        // Return cached value if available to prevent recalculation on every render
        if let cached = cachedTabNumbers[tab] {
            return cached
        }
        
        let number = calculateTabNumber(for: tab)

        // One-time debug log per tab value to understand hydration vs. fetch timing
        struct __ProfileTabLogCache { static var last: [String: String] = [:] }
        if __ProfileTabLogCache.last[tab.rawValue] != number {
            let hasCachedData = (viewModel.user != nil) || !viewModel.listeningHistory.isEmpty || viewModel.totalListeningHistoryCount > 0 || viewModel.cachedReviewCount > 0 || viewModel.replyCount > 0
            let playlistsCount = UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds")?.count ?? viewModel.playlists.count
            print("[ProfileView] tabNumber tab=\(tab.rawValue) value=\(number) hasCachedData=\(hasCachedData) listensTotal=\(viewModel.totalListeningHistoryCount) historyItems=\(viewModel.listeningHistory.count) reviewsLive=\(viewModel.userFavorites.count) reviewsCached=\(viewModel.cachedReviewCount) replies=\(viewModel.replyCount) playlists=\(playlistsCount)")
            __ProfileTabLogCache.last[tab.rawValue] = number
        }
        cachedTabNumbers[tab] = number
        return number
    }
    
    // Separate calculation function for tab numbers
    private func calculateTabNumber(for tab: ProfileTab) -> String {
        // Always return a stable number once we have any data
        // This prevents the bouncing between placeholder and actual values
        
            // Prefer cached ProfileSummary snapshot immediately for first paint
            let summary = getCachedProfileSummary()
            switch tab {
        case .listens:
            // Check if user has access to listening history features
                let hasAccess = FeatureFlags.enableProfileSummary || viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
            
            if !hasAccess {
                return "0" // Stable value for non-Apple Music users
            }
            
            // Return cached count immediately if available
            if let s = summary, s.listens > 0 {
                return "\(s.listens)"
            } else if FeatureFlags.enableProfileSummary, viewModel.summaryListensCount > 0 {
                return "\(viewModel.summaryListensCount)"
            } else if viewModel.totalListeningHistoryCount > 0 {
                return "\(viewModel.totalListeningHistoryCount)"
            } else if !viewModel.listeningHistory.isEmpty {
                return "\(viewModel.listeningHistory.count)"
            } else {
                return "0" // Stable fallback instead of "—"
            }
            
        case .reviews:
            // Use summary count if available, otherwise legacy count
            if let s = summary, s.reviews > 0 {
                return "\(s.reviews)"
            } else if FeatureFlags.enableProfileSummary, viewModel.summaryReviewsCount > 0 {
                return "\(viewModel.summaryReviewsCount)"
            } else {
                return "\(max(reviewsCount, 0))"
            }
            
        case .playlists:
            let hasAccess = FeatureFlags.enableProfileSummary || viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
            
            if !hasAccess {
                return "0" // Stable value for non-Apple Music users
            }
            
            // Return cached count immediately
            if let s = summary, s.playlists > 0 {
                return "\(s.playlists)"
            } else if FeatureFlags.enableProfileSummary, viewModel.summaryPlaylistsCount > 0 {
                return "\(viewModel.summaryPlaylistsCount)"
            } else {
                let selectedPlaylistIds = Set(UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds") ?? [])
                return "\(selectedPlaylistIds.count)"
            }
            
        case .replies:
            // Use summary count if available, otherwise legacy count
            if let s = summary, s.replies > 0 {
                return "\(s.replies)"
            } else if FeatureFlags.enableProfileSummary, viewModel.summaryRepliesCount > 0 {
                return "\(viewModel.summaryRepliesCount)"
            } else {
                return "\(max(viewModel.replyCount, 0))"
            }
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
            AppColors.background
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
            .onChange(of: repliesNavigationState) { _ in }
            // Listen for clear review state notification
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ClearReviewState"))) { _ in
                selectedReviewForDetail = nil
                activeDiscoveryForDetail = nil
            }
            // Refresh reviews tab when a review is deleted anywhere in the app
            .onReceive(NotificationCenter.default.publisher(for: .reviewDeleted)) { _ in
                // Clear tab number cache to update counts immediately
                clearTabNumberCache()
                Task {
                    await viewModel.forceRefreshUserFavorites()
                }
            }
    }
    

    var body: some View {
        reviewDetailFullScreenCover
    }
    
    // (replies navigation handling moved to RepliesView.swift)
}



// (metadata helpers relocated alongside their callers)
// (review components moved to Views/Profile/UnifiedReviewsView.swift)

// MARK: - ProfileView Extension
private extension ProfileView {
    // Read-only helper: pull a cached ProfileSummary snapshot using the resolved user id
    func getCachedProfileSummary() -> ProfileSummary? {
        guard FeatureFlags.enableProfileSummary else { return nil }
        // Resolve user id from view model first (fast path), else from auth if available
        if let idString = viewModel.user?.id ?? AuthService.shared.session?.user.id.uuidString {
            return CacheService.shared.load(type: ProfileSummary.self, for: "profile_summary_\(idString)")
        }
        return nil
    }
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
struct RecentlyPlayedView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedSong: Song? = nil
    @State private var showActionDialog = false
    @State private var showReviewModal = false
    
    var body: some View {
        NavigationView {
            ZStack {
                AppColors.background.ignoresSafeArea(edges: .top)
                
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
            Button("Review Song") { showReviewModal = true }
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
            ArtworkView(item: .song(song))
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
                .fill(AppColors.background)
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

// Removed: EmptyFollowersFollowingView (unused legacy component)

// (replies components moved to Views/Profile/RepliesView.swift)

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




