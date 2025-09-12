import SwiftUI
import Kingfisher
import Combine

struct UnifiedProfileView: View {
    let userID: UUID
    let isCurrentUser: Bool
    
    @StateObject private var viewModel = ProfileViewModel.shared
    @StateObject private var userProfileViewModel = UserProfileViewModel()
    @StateObject private var homeViewModel = HomeViewModel()
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var musicPlatformAuthViewModel: MusicPlatformAuthViewModel
    @StateObject private var notificationService = NotificationService.shared
    
    // State for showing various sheets
    @State private var activeSheet: ActiveSheet?
    @State private var selectedProfileTab: ProfileTab = .reviews
    @State private var selectedFavoritesTab: FavoritesTab = .songs
    @State private var selectedSong: Song?
    @State private var selectedAlbum: Album?
    @State private var selectedArtist: String?
    @State private var refreshTrigger: Bool = false
    @State private var showSongReviews = false
    @State private var showAlbumReviews = false
    @State private var showArtistReviews = false
    @State private var showReviewCreation = false
    @State private var showRepliesSearch = false
    @State private var repliesSearchText = ""
    @State private var showPlaylistSelector = false
    
    @State private var showFollowers = false
    @State private var showFollowing = false
    
    // Replies tab navigation state (separate from DeepLinkService to avoid conflicts)
    @State private var repliesNavigationState: ProfileView.RepliesNavigationState? = nil
    
    // Local navigation state for reviews and discoveries (to avoid DeepLinkService conflicts)
    @State private var selectedReviewForDetail: UserFavorite? = nil
    @State private var activeDiscoveryForDetail: Discovery? = nil
    
    // Ratings state for the favorite views
    @State private var songRatings: [UUID: Double] = [:]
    @State private var albumRatings: [String: Double] = [:]
    @State private var artistRatings: [String: Double] = [:]
    
    // Computed properties for data access
    private var currentProfile: Profile? {
        isCurrentUser ? viewModel.user : userProfileViewModel.user
    }
    
    private var relationshipStatus: RelationshipStatus {
        isCurrentUser ? .isSelf : userProfileViewModel.relationshipStatus
    }
    
    private var canViewProfile: Bool {
        guard let user = currentProfile else { return false }
        if isCurrentUser { return true }
        
        let isPrivate = user.privacy_settings?.is_private_account ?? false
        return !isPrivate || relationshipStatus == .following || relationshipStatus == .isSelf
    }
    
    private var followers: [Profile] {
        isCurrentUser ? viewModel.followers : userProfileViewModel.followers
    }
    
    private var following: [Profile] {
        isCurrentUser ? viewModel.following : userProfileViewModel.following
    }
    
    private var userFavorites: [UserFavorite] {
        isCurrentUser ? viewModel.userFavorites : (userProfileViewModel.favoriteSongs + userProfileViewModel.favoriteAlbums + userProfileViewModel.favoriteArtists)
    }
    
    // Convert between FavoritesTab types
    private var profileFavoritesTab: Binding<ProfileView.FavoritesTab> {
        Binding(
            get: {
                switch self.selectedFavoritesTab {
                case .songs: return .songs
                case .albums: return .albums
                case .artists: return .artists
                }
            },
            set: { newValue in
                switch newValue {
                case .songs: self.selectedFavoritesTab = .songs
                case .albums: self.selectedFavoritesTab = .albums
                case .artists: self.selectedFavoritesTab = .artists
                }
            }
        )
    }
    
    private var friendFavoritesTab: Binding<FavoritesTab> {
        Binding(
            get: {
                switch self.selectedFavoritesTab {
                case .songs: return .songs
                case .albums: return .albums
                case .artists: return .artists
                }
            },
            set: { newValue in
                switch newValue {
                case .songs: self.selectedFavoritesTab = .songs
                case .albums: self.selectedFavoritesTab = .albums
                case .artists: self.selectedFavoritesTab = .artists
                }
            }
        )
    }
    
    private var isLoading: Bool {
        isCurrentUser ? viewModel.isLoading : userProfileViewModel.isLoading
    }
    
    enum ActiveSheet: Identifiable {
        case musicHistory, editProfile, followRequests
        case favoriteSongs, favoriteAlbums, favoriteArtists, recentlyPlayed
        
        var id: Self { self }
    }
    
    enum ProfileTab: String, CaseIterable {
        case listens = "Listens"
        case reviews = "Reviews"
        case playlists = "Playlists"
        case replies = "Replies"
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
    

    
    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                
                if isLoading {
                    ProgressView("Loading...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let user = currentProfile {
                    if canViewProfile {
                        VStack(spacing: 0) {
                            // Header with conditional buttons
                            headerView
                            
                            ScrollView {
                                LazyVStack(spacing: 0) {
                                    // Profile header
                                    UnifiedProfileHeaderView(
                                        user: user,
                                        isCurrentUser: isCurrentUser,
                                        viewModel: viewModel,
                                        userProfileViewModel: userProfileViewModel,
                                        activeSheet: $activeSheet,
                                        userID: userID
                                    )
                                    .environmentObject(authViewModel)
                                    
                                    Spacer().frame(height: 2)
                                    
                                    // Tab-specific action buttons
                                    tabActionButtons
                                    
                                    // Interactive stats tab bar
                                    tabBar
                                    
                                    // Search bar for replies (if applicable)
                                    if selectedProfileTab == .replies && showRepliesSearch && isCurrentUser {
                                        repliesSearchBar
                                    }
                                    
                                    // Main content for selected tab
                                    tabContent
                                }
                            }
                            .refreshable {
                                await refreshData()
                            }
                            .padding(.bottom, 20)
                            .gesture(
                                DragGesture()
                                    .onEnded { value in
                                        // Only apply tab swipe gesture when not on listens tab
                                        // The listens tab has its own horizontal scrolling that should take priority
                                        if selectedProfileTab != .listens {
                                            let threshold: CGFloat = 50
                                            let horizontalAmount = value.translation.width
                                            
                                            if abs(horizontalAmount) > threshold {
                                                if horizontalAmount > 0 {
                                                    // Swipe right - go to previous tab
                                                    navigateToPreviousTab()
                                                } else {
                                                    // Swipe left - go to next tab
                                                    navigateToNextTab()
                                                }
                                            }
                                        }
                                    }
                            )
                        }
                    } else {
                        // Private account view
                        privateAccountView
                    }
                } else {
                    // Error or not found view
                    errorView
                }
                
                NavigationLink(destination: FollowListView(profiles: followers, listType: .followers), isActive: $showFollowers) { EmptyView() }
                NavigationLink(destination: FollowListView(profiles: following, listType: .following), isActive: $showFollowing) { EmptyView() }
            }
            .onAppear {
                        // UnifiedProfileView ZStack appeared
            }
            .navigationBarHidden(true)
            .padding(.top, -16)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear {
            // UnifiedProfileView main view appeared
            
            Task {
                // Clear any stale deep link state to prevent random reviews from appearing
                DeepLinkService.shared.clearPendingNavigation()
                
                // Mark this profile as viewed for new music indicator
                if let profileId = currentProfile?.id {
                    NewMusicIndicatorService.shared.markProfileAsViewed(for: profileId)
                }
                
                // Load data in background for faster initial display
                await loadData()
                
                            // UnifiedProfileView data loaded
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .recentlyPlayed:
                if isCurrentUser {
                    RecentlyPlayedView(viewModel: viewModel)
                        .environmentObject(authViewModel)
                } else {
                    FriendRecentPlaysView(viewModel: userProfileViewModel)
                }
            default:
                UnifiedProfileSheetManager(
                    sheet: sheet,
                    isCurrentUser: isCurrentUser,
                    viewModel: viewModel,
                    userProfileViewModel: userProfileViewModel,
                    songRatings: $songRatings,
                    albumRatings: $albumRatings,
                    artistRatings: $artistRatings,
                    selectedSong: $selectedSong,
                    selectedAlbum: $selectedAlbum,
                    selectedArtist: $selectedArtist
                )
                .environmentObject(authViewModel)
            }
        }
        // Review feeds
        .fullScreenCover(isPresented: $showSongReviews) {
            SimpleReviewFeed.userReviews(
                userId: currentProfile?.id ?? "",
                title: "\(currentProfile?.displayName ?? currentProfile?.username ?? "User")'s Song Reviews",
                onReviewTapped: { review, profile in
                    // Handle review tap
                }
            )
        }
        .fullScreenCover(isPresented: $showAlbumReviews) {
            SimpleReviewFeed.userReviews(
                userId: currentProfile?.id ?? "",
                title: "\(currentProfile?.displayName ?? currentProfile?.username ?? "User")'s Album Reviews",
                onReviewTapped: { review, profile in
                    // Handle review tap
                }
            )
        }
        .fullScreenCover(isPresented: $showArtistReviews) {
            SimpleReviewFeed.userReviews(
                userId: currentProfile?.id ?? "",
                title: "\(currentProfile?.displayName ?? currentProfile?.username ?? "User")'s Artist Reviews",
                onReviewTapped: { review, profile in
                    // Handle review tap
                }
            )
        }
        // Handle replies tab navigation state
        .onChange(of: repliesNavigationState) { newState in
            if let state = newState {
                handleRepliesNavigation(state)
            }
        }
        // Local navigation for reviews and discoveries
        .fullScreenCover(item: $selectedReviewForDetail) { review in
            NavigationView {
                ReviewDetailView(favorite: review, profile: review.user, targetCommentId: nil)
                    .environmentObject(authViewModel)
            }
        }
        .fullScreenCover(item: $activeDiscoveryForDetail) { discovery in
            NavigationView {
                DiscoveryDetailView(discovery: discovery, profile: discovery.user, targetCommentId: nil)
                    .environmentObject(authViewModel)
            }
        }
        // Listen for clear review state notification
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ClearReviewState"))) { _ in
            selectedReviewForDetail = nil
            activeDiscoveryForDetail = nil
        }
    }
    
    // MARK: - Header View
    private var headerView: some View {
        HStack {
            Spacer()
            HStack(spacing: 12) {
                if isCurrentUser {
                    // Notification button (only for current user)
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
                            
                            // Notification badge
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
                    
                    // Settings button (only for current user)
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
                } else {
                    // For friends' profiles, maybe add a share or message button
                    Button(action: {
                        shareProfile()
                    }) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.primary)
                            .frame(width: 32, height: 32)
                            .background(
                                Circle()
                                    .fill(Color(.systemGray6))
                            )
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
    }
    
    // MARK: - Tab Action Buttons
    @ViewBuilder
    private var tabActionButtons: some View {
        if selectedProfileTab == .reviews {
                HStack {
                    // Followers and Following counts
                    followersFollowingCounts
                    
                    // Connected platforms
                    connectedPlatforms
                    
                    Spacer()
                    
                    // Add Review button (only for current user)
                    if isCurrentUser {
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
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .onAppear {
                                // UnifiedProfileView reviews tab action buttons appeared
                }
            } else if selectedProfileTab == .listens {
                HStack {
                    followersFollowingCounts
                    connectedPlatforms
                    
                    Spacer()
                    
                    // Recently Listened button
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
                .onAppear {
                                // UnifiedProfileView listens tab action buttons appeared
                }
            } else if selectedProfileTab == .playlists {
                HStack {
                    followersFollowingCounts
                    connectedPlatforms
                    
                    Spacer()
                    
                    // Only show Add Playlists button for current user
                    if isCurrentUser {
                        Button(action: { showPlaylistSelector = true }) {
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
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .onAppear {
                                // UnifiedProfileView playlists tab action buttons appeared
                }
            } else if selectedProfileTab == .replies {
                HStack {
                    followersFollowingCounts
                    connectedPlatforms
                    
                    Spacer()
                    
                    // Only show Search button for current user
                    if isCurrentUser {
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
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .onAppear {
                                // UnifiedProfileView replies tab action buttons appeared
                }
        }
    }
    
    // MARK: - Followers/Following Counts
    private var followersFollowingCounts: some View {
        HStack(spacing: 16) {
            Button(action: {
                showFollowers = true
            }) {
                HStack(spacing: 4) {
                    Text("\(followers.count)")
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                    Text("followers")
                        .appTextStyle(.caption)
                        .foregroundColor(.gray)
                }
            }
            .buttonStyle(PlainButtonStyle())
            
            Button(action: {
                showFollowing = true
            }) {
                HStack(spacing: 4) {
                    Text("\(following.count)")
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                    Text("following")
                        .appTextStyle(.caption)
                        .foregroundColor(.gray)
                }
            }
            .buttonStyle(PlainButtonStyle())
        }
    }
    
    // MARK: - Connected Platforms
    @ViewBuilder
    private var connectedPlatforms: some View {
        if isCurrentUser && !getConnectedPlatforms().isEmpty {
            HStack(spacing: 8) {
                ForEach(getConnectedPlatforms(), id: \.self) { platform in
                    platformLogo(for: platform)
                }
            }
            .padding(.leading, 12)
        }
    }
    
    // MARK: - Tab Bar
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
            if tab == .replies && isCurrentUser {
                Task {
                    await viewModel.forceRefreshReplyCount()
                }
            }
        }) {
            VStack(spacing: 1) {
                // Show number above label with smooth transitions
                let tabNumberText = tabNumber(for: tab)
                let isLoading = tabNumberText == "..."
                
                Text(tabNumberText)
                    .appTextStyle(.body)
                    .foregroundColor(selectedProfileTab == tab ? .primary : .gray)
                    .transition(.opacity.combined(with: .scale(0.9)))
                    .modifier(LoadingIndicatorModifier(isLoading: isLoading))
                
                Text(tab.rawValue)
                    .appTextStyle(.footnote)
                    .foregroundColor(selectedProfileTab == tab ? .primary : .gray)
                
                if selectedProfileTab == tab {
                    Rectangle()
                        .fill(Color.blue)
                        .frame(height: 2)
                        .transition(.opacity.combined(with: .move(edge: .leading)))
                } else {
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: 2)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
    
    // MARK: - Replies Search Bar
    @ViewBuilder
    private var repliesSearchBar: some View {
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
    
    // MARK: - Tab Content
    @ViewBuilder
    private var tabContent: some View {
        if selectedProfileTab == .listens {
            if isCurrentUser {
                ListensWrappedView(viewModel: viewModel)
                    .padding(.top, 8)
            } else {
                // Friend's listening history - use ListensWrappedView with wrapper
                ListensWrappedViewWrapper(viewModel: userProfileViewModel)
                    .padding(.top, 8)
            }
        } else if selectedProfileTab == .reviews {
            if isCurrentUser {
                // Use the existing FavoritesView for current user
                FavoritesView(
                    profileViewModel: viewModel,
                    selectedFavoritesTab: profileFavoritesTab,
                    selectedSong: $selectedSong,
                    selectedAlbum: $selectedAlbum,
                    selectedArtist: $selectedArtist,
                    refreshTrigger: $refreshTrigger,
                    showSongReviews: $showSongReviews,
                    showAlbumReviews: $showAlbumReviews,
                    showArtistReviews: $showArtistReviews,
                    startingSong: Binding.constant(nil as Song?),
                    startingAlbum: Binding.constant(nil as Album?),
                    startingArtist: Binding.constant(nil as String?),
                    homeViewModel: homeViewModel
                )
            } else {
                // Friend's reviews - use a simple view for friends
                VStack(spacing: 20) {
                    // Instagram-style tab bar
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            ForEach(FavoritesTab.allCases, id: \.self) { tab in
                                Button(action: { 
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        selectedFavoritesTab = tab
                                    }
                                }) {
                                    VStack(spacing: 0) {
                                        Image(systemName: tab.icon)
                                            .font(.system(size: 24, weight: .medium))
                                            .foregroundColor(selectedFavoritesTab == tab ? .primary : .gray)
                                            .frame(height: 44)
                                        
                                        // Instagram-style underline indicator
                                        Rectangle()
                                            .fill(selectedFavoritesTab == tab ? Color.primary : Color.clear)
                                            .frame(height: 1)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .buttonStyle(PlainButtonStyle())
                            }
                        }
                        
                        // Bottom border for the tab bar
                        Rectangle()
                            .fill(Color.gray.opacity(0.2))
                            .frame(height: 1)
                    }
                    
                    // Content based on selection
                    VStack(alignment: .leading, spacing: 0) {
                        switch selectedFavoritesTab {
                        case .songs:
                            if userProfileViewModel.favoriteSongs.isEmpty {
                                emptyStateView(message: "No favorite songs yet")
                            } 
                            else {
                                LazyVStack(spacing: 12) {
                                    ForEach(userProfileViewModel.favoriteSongs) { favorite in
                                        UserFavoriteRow(favorite: favorite)
                                    }
                                }
                                .padding(.horizontal, 20)
            
                            }
                        case .albums:
                            if userProfileViewModel.favoriteAlbums.isEmpty {
                                emptyStateView(message: "No favorite albums yet")
                            } else {
                                LazyVStack(spacing: 12) {
                                    ForEach(userProfileViewModel.favoriteAlbums) { favorite in
                                        UserFavoriteRow(favorite: favorite)
                                    }
                                }
                                .padding(.horizontal, 20)
                            }
                        case .artists:
                            if userProfileViewModel.favoriteArtists.isEmpty {
                                emptyStateView(message: "No favorite artists yet")
                            } else {
                                LazyVStack(spacing: 12) {
                                    ForEach(userProfileViewModel.favoriteArtists) { favorite in
                                        UserFavoriteRow(favorite: favorite)
                                    }
                                }
                                .padding(.horizontal, 20)
                            }
                        }
                    }
                }
            }
        } else if selectedProfileTab == .playlists {
            if isCurrentUser {
                PlaylistsView(viewModel: viewModel)
                    .padding(.top, 8)
            } else {
                UserPlaylistsView(viewModel: userProfileViewModel)
                    .padding(.top, 8)
            }
        } else if selectedProfileTab == .replies && isCurrentUser {

            RepliesView(
                viewModel: viewModel, 
                searchText: repliesSearchText, 
                navigationState: $repliesNavigationState,
                selectedReviewForDetail: $selectedReviewForDetail,
                activeDiscoveryForDetail: $activeDiscoveryForDetail
            )
            .padding(.top, 8)
        }
    }
    
    // MARK: - Private Account View
    private var privateAccountView: some View {
        VStack(spacing: 20) {
            Spacer()
            
            Image(systemName: "lock.fill")
                .font(.system(size: 40, weight: .bold))
                .foregroundColor(.secondary)

            Text("This Account is Private")
                .font(.title2)
                .fontWeight(.bold)

            Text("Follow this account to see their music activity.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            
            Spacer()
        }
    }
    
    // MARK: - Error View
    private var errorView: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.slash")
                .font(.system(size: 50))
                .foregroundColor(.gray)
            
            Text("Profile Not Found")
                .font(.title2)
                .fontWeight(.semibold)
            
            Text("This user's profile could not be loaded.")
                .foregroundColor(.secondary)
        }
        .padding()
    }
    
    // MARK: - Helper Methods
    
    private var availableTabs: [ProfileTab] {
        if isCurrentUser {
            // For current user, always show all tabs to prevent glitching
            return ProfileTab.allCases
        } else {
            // For friends, show listens, reviews, and playlists
            return [.listens, .reviews, .playlists]
        }
    }
    
    @State private var hasInitializedTabs = false
    
    private func tabNumber(for tab: ProfileTab) -> String {
        // Use cached values when available to prevent flickering
        let hasCachedData = currentProfile != nil || 
            (isCurrentUser ? (!viewModel.listeningHistory.isEmpty || viewModel.totalListeningHistoryCount > 0) : 
                             !userProfileViewModel.listeningHistory.isEmpty)
        
        // If we have any cached data, show it immediately to prevent glitchy "—" behavior
        if hasCachedData {
            switch tab {
            case .listens:
                if isCurrentUser {
                    // Show cached count if available, otherwise show 0
                    if viewModel.totalListeningHistoryCount > 0 {
                        return "\(viewModel.totalListeningHistoryCount)"
                    } else if !viewModel.listeningHistory.isEmpty {
                        return "\(viewModel.listeningHistory.count)"
                    } else {
                        return "0" // Show 0 instead of "—" to prevent glitchy behavior
                    }
                } else {
                    // Friend's listening history
                    let count = userProfileViewModel.listeningHistory.count
                    return "\(max(count, 0))"
                }
                
            case .reviews:
                // Always show a number to prevent glitchy behavior
                return "\(max(userFavorites.count, 0))"
                
            case .playlists:
                if isCurrentUser {
                    let selectedPlaylistIds = Set(UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds") ?? [])
                    return "\(selectedPlaylistIds.count)"
                } else {
                    return "\(max(userProfileViewModel.playlists.count, 0))"
                }
                
            case .replies:
                if isCurrentUser {
                    return "\(max(viewModel.replyCount, 0))"
                }
                return "0"
            }
        }
        
        // Show a subtle loading indicator instead of "—" to prevent jarring changes
        if isLoading {
            return "..." // Subtle loading indicator
        }
        
        // Only show "—" if we have absolutely no data at all and not loading
        // This prevents the glitchy flickering behavior
        return "—"
    }
    
    private func getConnectedPlatforms() -> [String] {
        guard isCurrentUser else { return [] }
        
        var platforms: [String] = []
        
        for connection in viewModel.platformConnections {
            if connection.isActive {
                if let platform = connection.platform {
                    platforms.append(platform.name)
                } else {
                    // Fallback based on platform ID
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
    
    private func shareProfile() {
        // Implement profile sharing
        guard let user = currentProfile else { return }
        let shareText = "Check out \(user.displayName ?? user.username ?? "this user")'s profile on Snare!"
        
        let activityViewController = UIActivityViewController(
            activityItems: [shareText],
            applicationActivities: nil
        )
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(activityViewController, animated: true)
        }
    }
    
    private func loadData() async {
        if isCurrentUser {
            await viewModel.fetchData()
            await loadAllRatings()
            await notificationService.fetchNotifications()
        } else {
            guard let currentUserID = authViewModel.user?.id else { return }
            await userProfileViewModel.loadData(for: userID, currentUserID: currentUserID)
        }
    }
    
    private func refreshData() async {
        if isCurrentUser {
            await SyncManager.shared.quickSync()
            await viewModel.forceRefreshAll()
            await loadAllRatings()
        } else {
            guard let currentUserID = authViewModel.user?.id else { return }
            await userProfileViewModel.loadData(for: userID, currentUserID: currentUserID)
        }
    }
    
    private func loadAllRatings() async {
        // Load ratings for current user
        if isCurrentUser {
            // Implementation for loading ratings
        }
    }
    
    private func navigateToNextTab() {
        let allTabs = availableTabs
        guard let currentIndex = allTabs.firstIndex(of: selectedProfileTab) else { return }
        
        let nextIndex = (currentIndex + 1) % allTabs.count
        selectedProfileTab = allTabs[nextIndex]
        
        // Refresh reply count when switching to replies tab
        if selectedProfileTab == .replies && isCurrentUser {
            Task {
                await viewModel.forceRefreshReplyCount()
            }
        }
    }
    
    private func navigateToPreviousTab() {
        let allTabs = availableTabs
        guard let currentIndex = allTabs.firstIndex(of: selectedProfileTab) else { return }
        
        let previousIndex = currentIndex == 0 ? allTabs.count - 1 : currentIndex - 1
        selectedProfileTab = allTabs[previousIndex]
        
        // Refresh reply count when switching to replies tab
        if selectedProfileTab == .replies && isCurrentUser {
            Task {
                await viewModel.forceRefreshReplyCount()
            }
        }
    }
    
    // MARK: - Replies Navigation Handler
    private func handleRepliesNavigation(_ state: ProfileView.RepliesNavigationState) {
        Task {
            switch state {
            case .review(let reviewId):
                if let review = await viewModel.fetchReview(byId: reviewId) {
                    await MainActor.run {
                        // Use local navigation instead of DeepLinkService to avoid conflicts
                        self.selectedReviewForDetail = review
                        self.repliesNavigationState = nil // Clear the navigation state
                    }
                }
            case .discovery(let discoveryId):
                if let discoveryIdUUID = UUID(uuidString: discoveryId),
                   let discovery = try? await DiscoveryService.shared.fetchDiscoveryById(discoveryIdUUID) {
                    await MainActor.run {
                        // Use local navigation instead of DeepLinkService to avoid conflicts
                        self.activeDiscoveryForDetail = discovery
                        self.repliesNavigationState = nil // Clear the navigation state
                    }
                }
            case .comment(let commentId, let parentType):
                // For comments, we need to navigate to the parent content first
                switch parentType {
                case .review(let reviewId):
                    if let review = await viewModel.fetchReview(byId: reviewId) {
                        await MainActor.run {
                            // Use local navigation instead of DeepLinkService to avoid conflicts
                            self.selectedReviewForDetail = review
                            self.repliesNavigationState = nil // Clear the navigation state
                        }
                    }
                case .discovery(let discoveryId):
                    if let discoveryIdUUID = UUID(uuidString: discoveryId),
                       let discovery = try? await DiscoveryService.shared.fetchDiscoveryById(discoveryIdUUID) {
                        await MainActor.run {
                            // Use local navigation instead of DeepLinkService to avoid conflicts
                            self.activeDiscoveryForDetail = discovery
                            self.repliesNavigationState = nil // Clear the navigation state
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Helper Views

private func emptyStateView(message: String) -> some View {
    VStack(spacing: 16) {
        Image(systemName: "star.circle")
            .appTextStyle(.display)
            .foregroundColor(.secondary)
        
        VStack(spacing: 8) {
            Text("No Favorites Yet")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.primary)
            
            Text(message)
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 40)
    .padding(.top, 100)
}

struct UserFavoriteRow: View {
    let favorite: UserFavorite
    
    var body: some View {
        HStack(spacing: 16) {
            // MARK: - Artwork
            Group {
                // If it's an artist review, use the dedicated ArtistArtworkView
                if favorite.itemType == "artist", let artistName = favorite.artist {
                    ArtworkView(item: .artist(name: artistName, url: extractArtworkUrlFromMetadata(favorite.itemMetadata)))
                        .frame(width: 56, height: 56)
                        .cornerRadius(12)
                        .clipped()
                } else {
                    // For songs and albums, use the existing metadata URL
                    let artworkUrl = extractArtworkUrlFromMetadata(favorite.itemMetadata)
                    if let song = favorite.toSong() {
                        ArtworkView(item: .song(song))
                            .frame(width: 56, height: 56)
                            .cornerRadius(12)
                            .clipped()
                    } else if let album = favorite.toAlbum() {
                        ArtworkView(item: .album(name: album.title, artist: album.artist, url: album.artworkUrl))
                            .frame(width: 56, height: 56)
                            .cornerRadius(12)
                            .clipped()
                    } else {
                        placeholderView
                    }
                }
            }
            
            // MARK: - Content Info
            VStack(alignment: .leading, spacing: 4) {
                Text(favorite.title ?? "Unknown")
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(favorite.artist ?? "Unknown Artist")
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                if let rating = favorite.rating, rating > 0 {
                    HStack(spacing: 4) {
                        ForEach(1...5, id: \.self) { index in
                            Image(systemName: index <= Int(round(rating)) ? "star.fill" : "star")
                                .appTextStyle(.caption)
                                .foregroundColor(.yellow)
                        }
                    }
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
    }
    
    private var placeholderView: some View {
        Rectangle()
            .fill(Color(.systemGray5))
            .frame(width: 56, height: 56)
            .cornerRadius(12)
            .overlay(
                Image(systemName: getPlaceholderIcon())
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
            )
    }
    
    private func getPlaceholderIcon() -> String {
        switch favorite.itemType {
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
}

// MARK: - Helper Functions
private func extractArtworkUrlFromMetadata(_ metadata: String?) -> String {
    guard let metadataString = metadata,
          let metadataData = metadataString.data(using: .utf8),
          let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] else {
        return ""
    }
    
    let possibleKeys = ["artworkUrl", "albumArtUrl", "artwork_url", "album_art_url", "imageUrl", "image_url"]
    
    for key in possibleKeys {
        if let url = metadata[key] as? String, !url.isEmpty {
            return url
        }
    }
    
    return ""
}

// MARK: - ListensWrappedViewWrapper for UserProfileViewModel

struct ListensWrappedViewWrapper: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @State private var showSongsHistory = false
    @State private var showAlbumsHistory = false
    @State private var showArtistsHistory = false
    @State private var currentPage = 0
    
    var body: some View {
        VStack(spacing: 0) {
            // Horizontal scrolling sections
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        // Top Artists Section
                        TopMusicSection(
                            title: "Top Artists",
                            items: Array(viewModel.artistDisplayItems.prefix(5)),
                            onSeeMore: { showArtistsHistory = true },
                            onItemTapped: nil
                        )
                        .id("artists")
                        .background(
                            GeometryReader { geometry in
                                Color.clear
                                    .preference(key: ScrollOffsetPreferenceKey.self, value: geometry.frame(in: .named("scroll")).minX)
                                    .onPreferenceChange(ScrollOffsetPreferenceKey.self) { value in
                                        let screenWidth = UIScreen.main.bounds.width
                                        let page = Int(round(-value / screenWidth))
                                        currentPage = max(0, min(2, page))
                                    }
                            }
                        )
                        
                        // Top Songs Section
                        TopMusicSection(
                            title: "Top Songs",
                            items: Array(viewModel.songDisplayItems.prefix(5)),
                            onSeeMore: { showSongsHistory = true },
                            onItemTapped: nil
                        )
                        .id("songs")
                        
                        // Top Albums Section
                        TopMusicSection(
                            title: "Top Albums",
                            items: Array(viewModel.albumDisplayItems.prefix(5)),
                            onSeeMore: { showAlbumsHistory = true },
                            onItemTapped: nil
                        )
                        .id("albums")
                    }
                }
                .coordinateSpace(name: "scroll")
                .scrollTargetBehavior(.paging)
            }
            
            // Page indicators - centered
            HStack(spacing: 8) {
                Circle()
                    .fill(currentPage == 0 ? AppColors.accent : Color.secondary.opacity(0.25))
                    .frame(width: 8, height: 8)
                Circle()
                    .fill(currentPage == 1 ? AppColors.accent : Color.secondary.opacity(0.25))
                    .frame(width: 8, height: 8)
                Circle()
                    .fill(currentPage == 2 ? AppColors.accent : Color.secondary.opacity(0.25))
                    .frame(width: 8, height: 8)
            }
            .padding(.top, 12)
            .padding(.bottom, 4)
        }

        .onAppear {
            Task {
                await viewModel.fetchListeningHistory()
                viewModel.updateSelectedFilters(timePeriod: .thirtyDays, contentType: nil)
            }
        }
        .sheet(isPresented: $showSongsHistory) {
            ModernListeningHistoryView(viewModel: viewModel)
                .onAppear {
                    viewModel.updateSelectedFilters(timePeriod: nil, contentType: ListeningHistoryContentType.songs)
                }
        }
        .sheet(isPresented: $showAlbumsHistory) {
            ModernListeningHistoryView(viewModel: viewModel)
                .onAppear {
                    viewModel.updateSelectedFilters(timePeriod: nil, contentType: ListeningHistoryContentType.albums)
                }
        }
        .sheet(isPresented: $showArtistsHistory) {
            ModernListeningHistoryView(viewModel: viewModel)
                .onAppear {
                    viewModel.updateSelectedFilters(timePeriod: nil, contentType: ListeningHistoryContentType.artists)
                }
        }
    }
}



 
