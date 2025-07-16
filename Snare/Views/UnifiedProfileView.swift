import SwiftUI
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
    @State private var selectedProfileTab: ProfileTab = .listens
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
        case musicHistory, editProfile, followRequests, followers, following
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
                                    
                                    Spacer().frame(height: 8)
                                    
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
                        }
                    } else {
                        // Private account view
                        privateAccountView
                    }
                } else {
                    // Error or not found view
                    errorView
                }
            }
            .navigationBarHidden(true)
            .padding(.top, -16)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear {
            Task {
                await loadData()
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .recentlyPlayed:
                if isCurrentUser {
                    RecentlyPlayedView(viewModel: viewModel)
                } else {
                    RecentlyPlayedViewWrapper(viewModel: userProfileViewModel)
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
    }
    
    // MARK: - Header View
    private var headerView: some View {
        HStack {
            Spacer()
            HStack(spacing: 12) {
                if isCurrentUser {
                    // Notification button (only for current user)
                    Button(action: {
                        activeSheet = .followRequests
                    }) {
                        ZStack {
                            Image(systemName: "bell")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(.black)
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
                            }
                        }
                    }
                    
                    // Settings button (only for current user)
                    Button(action: {
                        activeSheet = .editProfile
                    }) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.black)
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
                            .foregroundColor(.black)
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
                                    .font(.system(size: 14, weight: .semibold))
                                Text(showReviewCreation ? "Cancel" : "Add Review")
                                    .font(.system(size: 14, weight: .semibold))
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
                .padding(.bottom, 6)
            } else if selectedProfileTab == .listens {
                HStack {
                    followersFollowingCounts
                    connectedPlatforms
                    
                    Spacer()
                    
                    // Recently Listened button
                    Button(action: { activeSheet = .recentlyPlayed }) {
                        HStack(spacing: 6) {
                            Text("Recently Listened")
                                .font(.system(size: 14, weight: .semibold))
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
                .padding(.bottom, 6)
            } else if selectedProfileTab == .playlists && isCurrentUser {
                HStack {
                    followersFollowingCounts
                    connectedPlatforms
                    
                    Spacer()
                    
                    Button(action: { showPlaylistSelector = true }) {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .semibold))
                            Text("Add Playlists")
                                .font(.system(size: 14, weight: .semibold))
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
                .padding(.bottom, 6)
            } else if selectedProfileTab == .replies && isCurrentUser {
                HStack {
                    followersFollowingCounts
                    connectedPlatforms
                    
                    Spacer()
                    
                    Button(action: { showRepliesSearch.toggle() }) {
                        HStack(spacing: 6) {
                            Image(systemName: showRepliesSearch ? "xmark" : "magnifyingglass")
                                .font(.system(size: 14, weight: .semibold))
                            Text(showRepliesSearch ? "Cancel" : "Search")
                                .font(.system(size: 14, weight: .semibold))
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
                .padding(.bottom, 6)
        }
    }
    
    // MARK: - Followers/Following Counts
    private var followersFollowingCounts: some View {
        HStack(spacing: 16) {
            Button(action: { activeSheet = .followers }) {
                HStack(spacing: 4) {
                    Text("\(followers.count)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.black)
                    Text("followers")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(.gray)
                }
            }
            .buttonStyle(PlainButtonStyle())
            
            Button(action: { activeSheet = .following }) {
                HStack(spacing: 4) {
                    Text("\(following.count)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.black)
                    Text("following")
                        .font(.system(size: 12, weight: .regular))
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
                Button(action: { 
                    selectedProfileTab = tab
                    if tab == .replies && isCurrentUser {
                        Task {
                            await viewModel.forceRefreshReplyCount()
                        }
                    }
                }) {
                    VStack(spacing: 1) {
                        Text(tabNumber(for: tab))
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(selectedProfileTab == tab ? .black : .gray)
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: selectedProfileTab == tab ? .semibold : .medium))
                            .foregroundColor(selectedProfileTab == tab ? .black : .gray)
                        if selectedProfileTab == tab {
                            Rectangle()
                                .fill(Color.blue)
                                .frame(height: 2)
                        } else {
                            Rectangle()
                                .fill(Color.clear)
                                .frame(height: 2)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.top, 6)
    }
    
    // MARK: - Replies Search Bar
    @ViewBuilder
    private var repliesSearchBar: some View {
        HStack {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                
                TextField("Search replies...", text: $repliesSearchText)
                    .font(.system(size: 16, weight: .medium))
                    .textFieldStyle(PlainTextFieldStyle())
                
                if !repliesSearchText.isEmpty {
                    Button(action: { repliesSearchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16, weight: .medium))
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
                                            .foregroundColor(selectedFavoritesTab == tab ? .black : .gray)
                                            .frame(height: 44)
                                        
                                        // Instagram-style underline indicator
                                        Rectangle()
                                            .fill(selectedFavoritesTab == tab ? Color.black : Color.clear)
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
                            } else {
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
        } else if selectedProfileTab == .playlists && isCurrentUser {
            PlaylistsView(viewModel: viewModel)
                .padding(.top, 8)
        } else if selectedProfileTab == .replies && isCurrentUser {
            // RepliesView is defined in ProfileView.swift - for now, show a placeholder
            VStack(spacing: 16) {
                Image(systemName: "bubble.left.and.bubble.right")
                    .font(.system(size: 48))
                    .foregroundColor(.gray.opacity(0.4))
                Text("Replies feature coming soon")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.gray)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            return ProfileTab.allCases
        } else {
            // For friends, only show listens and reviews
            return [.listens, .reviews]
        }
    }
    
    private func tabNumber(for tab: ProfileTab) -> String {
        if isLoading || (currentProfile == nil && (isCurrentUser ? viewModel.listeningHistory.isEmpty : userProfileViewModel.listeningHistory.isEmpty)) {
            return "—"
        }
        
        switch tab {
        case .listens:
            if isCurrentUser {
                if viewModel.listeningHistory.isEmpty && viewModel.totalListeningHistoryCount == 0 {
                    return "—"
                }
                return "\(viewModel.totalListeningHistoryCount)"
            } else {
                return "\(userProfileViewModel.listeningHistory.count)"
            }
        case .reviews:
            return "\(userFavorites.count)"
        case .playlists:
            if isCurrentUser {
                let selectedPlaylistIds = Set(UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds") ?? [])
                return "\(selectedPlaylistIds.count)"
            }
            return "0"
        case .replies:
            if isCurrentUser {
                return "\(viewModel.replyCount)"
            }
            return "0"
        }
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
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.black)
        case "spotify":
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.green)
        default:
            HStack(spacing: 4) {
                Image(systemName: "music.note")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.gray)
                Text(platform)
                    .font(.system(size: 15, weight: .regular))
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
            await viewModel.fetchFavorites()
            await viewModel.fetchUserFavorites()
            await viewModel.fetchFollowerInfo()
            await viewModel.fetchReplyCount()
            await viewModel.fetchListeningHistory()
            await viewModel.fetchPlaylists()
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
            await viewModel.fetchUserFavorites()
            await viewModel.fetchReplyCount()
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
}

// MARK: - Helper Views

private func emptyStateView(message: String) -> some View {
    VStack(spacing: 16) {
        Image(systemName: "star.circle")
            .font(.system(size: 48, weight: .light))
            .foregroundColor(.secondary)
        
        VStack(spacing: 8) {
            Text("No Favorites Yet")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.primary)
            
            Text(message)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 40)
}

struct UserFavoriteRow: View {
    let favorite: UserFavorite
    
    var body: some View {
        HStack(spacing: 16) {
            // Artwork
            let artworkUrl = extractArtworkUrlFromMetadata(favorite.itemMetadata)
            
            Group {
                if !artworkUrl.isEmpty {
                    AsyncImage(url: URL(string: artworkUrl)) { phase in
                        switch phase {
                        case .empty:
                            placeholderView
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        case .failure:
                            placeholderView
                        @unknown default:
                            placeholderView
                        }
                    }
                    .frame(width: 56, height: 56)
                    .cornerRadius(12)
                    .clipped()
                } else {
                    placeholderView
                }
            }
            
            // Content info
            VStack(alignment: .leading, spacing: 4) {
                Text(favorite.title ?? "Unknown")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(favorite.artist ?? "Unknown Artist")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                if let rating = favorite.rating, rating > 0 {
                    HStack(spacing: 4) {
                        ForEach(1...5, id: \.self) { index in
                            Image(systemName: index <= Int(rating) ? "star.fill" : "star")
                                .font(.system(size: 12))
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
                    .font(.system(size: 16))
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
                            onSeeMore: { showArtistsHistory = true }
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
                            onSeeMore: { showSongsHistory = true }
                        )
                        .id("songs")
                        
                        // Top Albums Section
                        TopMusicSection(
                            title: "Top Albums",
                            items: Array(viewModel.albumDisplayItems.prefix(5)),
                            onSeeMore: { showAlbumsHistory = true }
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
                    .fill(currentPage == 0 ? Color.blue : Color.secondary.opacity(0.3))
                    .frame(width: 8, height: 8)
                Circle()
                    .fill(currentPage == 1 ? Color.blue : Color.secondary.opacity(0.3))
                    .frame(width: 8, height: 8)
                Circle()
                    .fill(currentPage == 2 ? Color.blue : Color.secondary.opacity(0.3))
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

 