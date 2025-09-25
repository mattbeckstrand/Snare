import SwiftUI
import Foundation

// MARK: - Color Extensions
private extension Color {
    static let spotifyGreen = Color(red: 29 / 255, green: 185 / 255, blue: 84 / 255)
}

struct UserProfileView: View {
    let userID: UUID
    /// Determines whether to show the custom navigation bar (with "Back" button) that this view normally embeds.
    /// When the view is pushed inside an existing NavigationStack (e.g. via NavigationLink) this should be set to `false`
    /// to prevent a second navigation bar appearing. Default is `true` so existing call-sites remain unchanged.
    var showCustomNavBar: Bool = true
    /// The tab index to return to when the back button is tapped (for deep link navigation)
    var sourceTab: Int? = nil
    @StateObject private var viewModel = UserProfileViewModel()
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isDismissing = false
    
    
    // Programmatic navigation state for follow lists
    @State private var showFollowers = false
    @State private var showFollowing = false
    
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
    @State private var showRepliesSearch = false
    @State private var repliesSearchText = ""
    @State private var selectedReviewForDetail: UserFavorite? = nil
    
    // New: Selected discovery to display in DiscoveryDetailView
    @State private var activeDiscoveryForDetail: Discovery? = nil
    
    // Block functionality
    @State private var showingBlockMenu = false
    @State private var showingBlockAlert = false
    @State private var showingUnblockAlert = false
    @State private var isUserBlocked = false
    @State private var showingReportUserSheet = false
    
    // Replies tab navigation state (separate from DeepLinkService to avoid conflicts)
    @State private var repliesNavigationState: RepliesNavigationState? = nil
    
    // Profile navigation for nested fullScreenCover presentation
    @State private var selectedProfileForNavigation: UUID? = nil

    // New: Interactive stats tab (matching ProfileView)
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
        // - viewModel.totalListeningHistoryCount > 0
        // - listeningHistory array non-empty
        let summary = getCachedProfileSummary()
        let hasListeningHistory =
            (summary?.listens ?? 0) > 0 ||
            viewModel.totalListeningHistoryCount > 0 ||
            !viewModel.listeningHistory.isEmpty
        // 3 tabs when no history (Reviews, Playlists, Replies); 4 when history exists
        return hasListeningHistory ? ProfileTab.allCases : [.reviews, .playlists, .replies]
    }

    // Read-only helper: pull a cached ProfileSummary snapshot for the viewed user
    private func getCachedProfileSummary() -> ProfileSummary? {
        guard FeatureFlags.enableProfileSummary else { return nil }
        // Prefer the explicit user id (we are viewing another user)
        let idString = userID.uuidString
        return CacheService.shared.load(type: ProfileSummary.self, for: "profile_summary_\(idString)")
    }
    
    // Default to showing the first available tab
    @State private var selectedProfileTab: ProfileTab = .reviews
    @State private var hasInitializedTabs = false
    
    // MARK: - ActiveSheet Enum
    enum ActiveSheet: Identifiable {
        case favoriteSongs, favoriteAlbums, favoriteArtists, listeningHistory, recentlyPlayed
        
        var id: Self { self }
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
    
    // Helper: total listens count from database
    private var totalListensCount: Int {
        return viewModel.totalListeningHistoryCount
    }
    
    // Helper: reviews count
    private var reviewsCount: Int {
        // Prefer live favorites count; fallback to cachedReviewCount to avoid initial 0
        let live = viewModel.userFavorites.count
        return live > 0 ? live : viewModel.cachedReviewCount
    }
    
    // Helper: tab number - smooth loading with cached values to prevent glitchy behavior
    private func tabNumber(for tab: ProfileTab) -> String {
        // Use cached values when available to prevent flickering
        let hasCachedData = viewModel.user != nil || !viewModel.listeningHistory.isEmpty || viewModel.totalListeningHistoryCount > 0
        var value = "—"
        
        if hasCachedData {
            switch tab {
            case .listens:
                let hasAccess = FeatureFlags.enableProfileSummary || viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
                if !hasAccess {
                    value = "0"
                } else if viewModel.totalListeningHistoryCount > 0 {
                    value = "\(viewModel.totalListeningHistoryCount)"
                } else if !viewModel.listeningHistory.isEmpty {
                    value = "\(viewModel.listeningHistory.count)"
                } else if FeatureFlags.enableProfileSummary, viewModel.summaryPlaylistsCount >= 0 {
                    value = "0"
                } else {
                    value = "0"
                }
            case .reviews:
                value = "\(max(reviewsCount, 0))"
            case .playlists:
                let hasAccess = FeatureFlags.enableProfileSummary || viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
                if !hasAccess {
                    value = "0"
                } else if FeatureFlags.enableProfileSummary, viewModel.summaryPlaylistsCount > 0 {
                    value = "\(viewModel.summaryPlaylistsCount)"
                } else {
                    value = "\(viewModel.playlists.count)"
                }
            case .replies:
                value = "\(max(viewModel.replyCount, 0))"
            }
        } else if viewModel.isLoading {
            value = "..."
        }
        
        struct __TabLogCache { static var last: [String: String] = [:] }
        if __TabLogCache.last[tab.rawValue] != value {
            print("[UserProfileView] tabNumber tab=\(tab.rawValue) value=\(value) hasCachedData=\(hasCachedData) listensTotal=\(viewModel.totalListeningHistoryCount) historyItems=\(viewModel.listeningHistory.count) reviewsLive=\(viewModel.userFavorites.count) reviewsCached=\(viewModel.cachedReviewCount) replies=\(viewModel.replyCount) playlists=\(viewModel.playlists.count)")
            __TabLogCache.last[tab.rawValue] = value
        }
        return value
    }
    
    // Helper: get connected platforms
    private func getConnectedPlatforms() -> [String] {
        var platforms: [String] = []
        
        for connection in viewModel.platformConnections {
            // Platform connections are already filtered for active in ViewModel
            if let platform = connection.platform {
                platforms.append(platform.name)
            } else {
                // Fallback to platform ID matching
                if connection.platformId.uuidString == "b715612c-4085-45a6-9894-83c77448d6e5" {
                    platforms.append("Spotify")
                } else if connection.platformId.uuidString == "245d86e8-4d9a-4e6b-8c6c-551b3830f4af" {
                    platforms.append("Apple Music")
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
                .foregroundColor(.spotifyGreen)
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
    
    var body: some View {
        Group {
            if showCustomNavBar {
                // When showing custom nav bar, don't wrap in NavigationView to prevent conflicts
                mainBodyContent
                    .navigationBarHidden(true)
                    .navigationBarBackButtonHidden(true)
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationBarTitleDisplayMode(.inline)
                    .navigationBarTitle("", displayMode: .inline)
            } else {
                // When not showing custom nav bar, wrap in NavigationView for system navigation
                NavigationView {
                    mainBodyContent
                        .navigationBarHidden(true)
                        .navigationBarTitleDisplayMode(.inline)
                        .navigationBarBackButtonHidden(true)
                        .toolbar(.hidden, for: .navigationBar)
                }
                .navigationViewStyle(StackNavigationViewStyle())
            }
        }
        .swipeToGoBack()
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .listeningHistory:
                ModernListeningHistoryView(viewModel: viewModel)
            case .recentlyPlayed:
                UserRecentlyPlayedView(viewModel: viewModel)
            case .favoriteSongs, .favoriteAlbums, .favoriteArtists:
                // Legacy favorites - can be removed
                EmptyView()
            }
        }
        .sheet(isPresented: Binding(get: { activeSheet == .recentlyPlayed }, set: { if !$0 { activeSheet = nil } })) {
            UserRecentlyPlayedView(viewModel: viewModel)
        }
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
        // Present nested UserProfileView for profile navigation
        .fullScreenCover(item: $selectedProfileForNavigation) { profileId in
            UserProfileView(userID: profileId, showCustomNavBar: true)
                .environmentObject(authViewModel)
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
        // Listen for profile navigation from mentions
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("NavigateToProfile"))) { notification in
            if let userId = notification.userInfo?["userId"] as? UUID {
                // Navigate to the profile - this will be handled by the parent view
                // For now, we'll just log it since this view is already showing a profile
            }
        }
        // Block alerts
        .alert("Block User", isPresented: $showingBlockAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Block", role: .destructive) {
                Task {
                    await blockUser()
                }
            }
        } message: {
            Text("Are you sure you want to block this user? They won't be able to see your profile or interact with you, and you won't see their content.")
        }
        .alert("Unblock User", isPresented: $showingUnblockAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Unblock", role: .destructive) {
                Task {
                    await unblockUser()
                }
            }
        } message: {
            Text("Are you sure you want to unblock this user? They will be able to see your profile and interact with you again.")
        }
        .confirmationDialog("Profile Options", isPresented: $showingBlockMenu, titleVisibility: .visible) {
            Button("Share Profile") {
                shareProfile()
            }
            Button("Report User", role: .destructive) {
                showingReportUserSheet = true
            }
            Button("Block User", role: .destructive) {
                showingBlockAlert = true
            }
            Button("Cancel", role: .cancel) { }
        }
        .sheet(isPresented: $showingReportUserSheet) {
            ReportUserSheet(reportedUserId: userID)
        }
        .onAppear {
            // UserProfileView main view appeared
            print("[Profile] UserProfileView onAppear for userID=\(userID.uuidString)")
            
            // Reset dismiss state when view appears
            isDismissing = false
            
            // Mark this profile as viewed for new music indicator
            NewMusicIndicatorService.shared.markProfileAsViewed(for: userID.uuidString)
            
            // Aggressively preload profile image if we have cached profile data
            if let cachedProfile = CacheService.shared.load(type: Profile.self, for: "user_profile_\(userID.uuidString)"),
               let avatarUrl = cachedProfile.avatarURL, !avatarUrl.isEmpty {
                
            }
            
            Task {
                // Load data in background for faster initial display
                // If authViewModel.user is nil but we're authenticated, try refreshing user data
                if authViewModel.user?.id == nil && authViewModel.isAuthenticated {
                    await authViewModel.refreshUser()
                }
                
                // Wait a bit longer for user to be available if needed
                var attempts = 0
                while authViewModel.user?.id == nil && authViewModel.isAuthenticated && attempts < 3 {
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                    attempts += 1
                }
                
                guard let currentUserIDString = authViewModel.user?.id else { 
                    return 
                }
                
                do {
                    print("[Profile] Starting loadData for userID=\(userID.uuidString) currentUserID=\(currentUserIDString)")
                    await viewModel.loadData(for: userID, currentUserID: currentUserIDString)
                    print("[Profile] loadData success for userID=\(userID.uuidString)")
                    
                    // UserProfileView data loaded
                    
                    // Update selected tab to ensure it's valid based on available tabs
                    await MainActor.run {
                        // Only adjust selected tab once during initialization to prevent glitching
                        if !hasInitializedTabs {
                            // Simple logic: if current tab isn't available, pick the first one
                            if !availableTabs.contains(selectedProfileTab) {
                                selectedProfileTab = availableTabs.first ?? .reviews
                            }
                            hasInitializedTabs = true
                        }
                    }
                    
                    // Check if current user has blocked this user
                    if let currentUserId = UUID(uuidString: currentUserIDString) {
                        isUserBlocked = (try? await BlockService.shared.isUserBlocked(by: currentUserId, blockedId: userID)) ?? false
                    }
                } catch {
                    print("[Profile][Error] loadData failed for userID=\(userID.uuidString): \(error)")
                    // If profile is not found (possibly due to blocking), dismiss the view
                    await MainActor.run {
                        print("[Profile][Dismiss] Dismissing UserProfileView due to load error")
                        dismiss()
                    }
                }
            }
        }
        // Remove forced light mode to allow dark mode
    }
    
    @ViewBuilder
    private var mainBodyContent: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea(edges: .top)
            
            if viewModel.isLoading {
                ProgressView("Loading Profile...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let user = viewModel.user {
                mainContentView(for: user)
            } else {
                errorView
            }
            
            // Followers/Following navigation handled by fullScreenCover below
        }
        .onAppear {
                    // UserProfileView ZStack appeared
        }
    }
    
    @ViewBuilder
    private func mainContentView(for user: Profile) -> some View {
        let isPrivate = user.privacy_settings?.is_private_account ?? false
        let canViewProfile = !isPrivate || viewModel.relationshipStatus == .following || viewModel.relationshipStatus == .isSelf
        
        if !canViewProfile {
            privateAccountView(for: user)
        } else {
            fullProfileView(for: user)
        }
    }
    
    @ViewBuilder
    private func privateAccountView(for user: Profile) -> some View {
        VStack {
            // Show the same custom navigation bar (includes back + ellipsis)
            customNavigationBar
            
            UserProfileHeaderView(
                user: user,
                viewModel: viewModel,
                userID: userID,
                activeSheet: $activeSheet,
                isUserBlocked: isUserBlocked,
                onBlockAction: {
                    if isUserBlocked {
                        showingUnblockAlert = true
                    } else {
                        showingBlockAlert = true
                    }
                }
            )
            .padding(.bottom, 16)
            
            Spacer()
            
            Image(systemName: "lock.fill")
                .font(.system(size: 40, weight: .bold))
                .foregroundColor(.secondary)
            
            Text("This Account is Private")
                .font(.title2)
                .fontWeight(.bold)
                .padding(.top, 8)
            
            Text("Follow this account to see their favorites and activity.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            
            Spacer()
        }
    }
    
    @ViewBuilder
    private func fullProfileView(for user: Profile) -> some View {
        VStack(spacing: 0) {
            // Always show custom navigation bar, but with different content based on showCustomNavBar
            customNavigationBar
            
            ScrollView {
                LazyVStack(spacing: 0) {
                    UserProfileHeaderView(
                        user: user,
                        viewModel: viewModel,
                        userID: userID,
                        activeSheet: $activeSheet,
                        isUserBlocked: isUserBlocked,
                        onBlockAction: {
                            if isUserBlocked {
                                showingUnblockAlert = true
                            } else {
                                showingBlockAlert = true
                            }
                        }
                    )

                    // Spacing between header and content buttons
                    Spacer().frame(height: 12)

                    contextButtonsView
                    tabBarView
                    searchBarView
                    mainTabContentView
                }
            }
            .refreshable {
                guard let currentUserIDString = authViewModel.user?.id else { return }
                await viewModel.loadData(for: userID, currentUserID: currentUserIDString)
            }
        }
    }
    
    @ViewBuilder
    private var customNavigationBar: some View {
        HStack {
            // Always show back button - the showCustomNavBar parameter is no longer needed
            FrostedIconButton(systemName: "chevron.left", action: { 
                if !isDismissing {
                    isDismissing = true
                    
                    // If we have a source tab, post a notification to switch tabs
                    if let sourceTab = sourceTab {
                        NotificationCenter.default.post(
                            name: NSNotification.Name("SwitchToTab"),
                            object: nil,
                            userInfo: ["tabIndex": sourceTab]
                        )
                    }
                    
                    // Add a small delay to prevent rapid dismissal
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        dismiss() 
                    }
                }
            })
                .padding(.leading, 20)
            
            Spacer()
            
            // Block button in top right corner (only show for other users)
            if viewModel.relationshipStatus != .isSelf {
                FrostedIconButton(systemName: "ellipsis", action: onBlockAction)
                    .padding(.trailing, 20)
            } else {
                // Add empty space to maintain alignment when ellipsis is hidden
                Spacer()
                    .frame(width: 54) // Same width as FrostedIconButton + padding
            }
            

        }
        .padding(.top, 4)
        .padding(.bottom, 8)
    }
    
    // MARK: - Actions
    
    private func onBlockAction() {
        if isUserBlocked {
            showingUnblockAlert = true
        } else {
            showingBlockMenu = true
        }
    }
    
    @ViewBuilder
    private var contextButtonsView: some View {
        Group {
            if selectedProfileTab == .reviews {
                reviewsContextButtons
            } else if selectedProfileTab == .listens {
                listensContextButtons
            } else if selectedProfileTab == .playlists {
                playlistsContextButtons
            } else if selectedProfileTab == .replies {
                repliesContextButtons
            }
        }
    }
    
    @ViewBuilder
    private var reviewsContextButtons: some View {
        HStack {
            followersFollowingButtons
            
            // Only show platform logos if user has listening history access - only Apple Music users get full access
            let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
            
            if hasAccess && !getConnectedPlatforms().isEmpty {
                HStack(spacing: 8) {
                    ForEach(getConnectedPlatforms(), id: \.self) { platform in
                        platformLogo(for: platform)
                    }
                }
                .padding(.leading, 12)
            }
            
            Spacer()
            
            // Only show "Recently Listened" button if user has listening history access
            if hasAccess {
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
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }
    
    @ViewBuilder
    private var listensContextButtons: some View {
        HStack {
            followersFollowingButtons
            
            // Only show platform logos if user has listening history access - only Apple Music users get full access
            let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
            
            if hasAccess && !getConnectedPlatforms().isEmpty {
                HStack(spacing: 8) {
                    ForEach(getConnectedPlatforms(), id: \.self) { platform in
                        platformLogo(for: platform)
                    }
                }
                .padding(.leading, 12)
            }
            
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
        .padding(.bottom, 6)
    }
    
    @ViewBuilder
    private var playlistsContextButtons: some View {
        HStack {
            followersFollowingButtons
            
            // Only show platform logos if user has listening history access - only Apple Music users get full access
            let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
            
            if hasAccess && !getConnectedPlatforms().isEmpty {
                HStack(spacing: 8) {
                    ForEach(getConnectedPlatforms(), id: \.self) { platform in
                        platformLogo(for: platform)
                    }
                }
                .padding(.leading, 12)
            }
            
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
        .padding(.bottom, 6)
    }
    
    @ViewBuilder
    private var repliesContextButtons: some View {
        HStack {
            followersFollowingButtons
        
            // Only show platform logos if user has listening history access - only Apple Music users get full access
            let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }
            
            if hasAccess && !getConnectedPlatforms().isEmpty {
                HStack(spacing: 8) {
                    ForEach(getConnectedPlatforms(), id: \.self) { platform in
                        platformLogo(for: platform)
                    }
                }
                .padding(.leading, 12)
            }
            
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
        .padding(.bottom, 6)
    }
    
    @ViewBuilder
    private var followersFollowingButtons: some View {
        HStack(spacing: 16) {
            Button(action: {
                showFollowers = true
            }) {
                HStack(spacing: 4) {
                    Text("\(viewModel.followers.count)")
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
                    Text("\(viewModel.following.count)")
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
    
    @ViewBuilder
    private var tabBarView: some View {
        HStack(spacing: 0) {
            ForEach(availableTabs, id: \.self) { tab in
                tabButton(for: tab)
            }
        }
        .padding(.top, 2)
    }
    
    private func tabButton(for tab: ProfileTab) -> some View {
        Button(action: {
            selectedProfileTab = tab
            // Refresh reply count when replies tab is selected
            if tab == .replies {
                Task {
                    if let userID = viewModel.currentUserID {
                        await viewModel.fetchReplyCount(for: userID)
                    }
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
    
    @ViewBuilder
    private var searchBarView: some View {
        if selectedProfileTab == .replies && showRepliesSearch {
            HStack {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .appTextStyle(.body)
                        .foregroundColor(.secondary)
                    
                    TextField("Search comments and reposts...", text: $repliesSearchText)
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
                        .opacity(0.8)
                )
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
        }
    }
    
    @ViewBuilder
    private var mainTabContentView: some View {
        Group {
            if selectedProfileTab == .listens {
                UserListensWrappedView(viewModel: viewModel)
                    .padding(.top, 12)
                    .transition(.opacity.combined(with: .move(edge: .leading)))
            } else if selectedProfileTab == .reviews {
                UserUnifiedReviewsView(viewModel: viewModel)
                    .transition(.opacity.combined(with: .move(edge: .leading)))
            } else if selectedProfileTab == .playlists {
                UserPlaylistsView(viewModel: viewModel)
                    .padding(.top, 4)
                    .transition(.opacity.combined(with: .move(edge: .leading)))
            } else if selectedProfileTab == .replies {
                RepliesView(viewModel: viewModel,
                            searchText: repliesSearchText,
                            navigationState: $repliesNavigationState,
                            selectedReviewForDetail: $selectedReviewForDetail,
                            activeDiscoveryForDetail: $activeDiscoveryForDetail)
                    .padding(.top, 4)
                    .transition(.opacity.combined(with: .move(edge: .leading)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: selectedProfileTab)
    }
    
    private func navigateToNextTab() {
        let allTabs = availableTabs
        guard let currentIndex = allTabs.firstIndex(of: selectedProfileTab) else { return }
        
        let nextIndex = (currentIndex + 1) % allTabs.count
        selectedProfileTab = allTabs[nextIndex]
        
        // Refresh reply count when switching to replies tab
        if selectedProfileTab == .replies {
            Task {
                if let userID = viewModel.currentUserID {
                    await viewModel.fetchReplyCount(for: userID)
                }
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
                if let userID = viewModel.currentUserID {
                    await viewModel.fetchReplyCount(for: userID)
                }
            }
        }
    }
    
    // MARK: - Share Profile Function
    private func shareProfile() {
        guard let user = viewModel.user else { return }
        
        let profileUrl = "https://snaremusic.app/user/\(user.id)"
        let shareText = "Check out @\(user.username ?? "this user")'s music profile on Snare!"
        
        let activityVC = UIActivityViewController(
            activityItems: [shareText, profileUrl],
            applicationActivities: nil
        )
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(activityVC, animated: true)
        }
    }
    
    // MARK: - Block Functions
    private func blockUser() async {
        guard let currentUserId = authViewModel.user?.id,
              let blockerId = UUID(uuidString: currentUserId) else {
            return
        }
        
        do {
            try await BlockService.shared.blockUser(blockerId: blockerId, blockedId: userID)
            await MainActor.run {
                isUserBlocked = true
                showingBlockAlert = false
            }
        } catch {
            // Error blocking user
        }
    }
    
    private func unblockUser() async {
        guard let currentUserId = authViewModel.user?.id,
              let blockerId = UUID(uuidString: currentUserId) else {
            return
        }
        
        do {
            try await BlockService.shared.unblockUser(blockerId: blockerId, blockedId: userID)
            await MainActor.run {
                isUserBlocked = false
                showingUnblockAlert = false
            }
        } catch {
            // Error unblocking user
        }
    }
    
    // MARK: - Replies Navigation Handler
    private func handleRepliesNavigation(_ state: RepliesNavigationState) {
        Task {
            switch state {
            case .review(let reviewId):
                if let review = await viewModel.fetchReview(byId: reviewId) {
                    await MainActor.run {
                        self.selectedReviewForDetail = review
                        self.repliesNavigationState = nil // Clear the navigation state
                    }
                }
            case .discovery(let discoveryId):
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
                    if let review = await viewModel.fetchReview(byId: reviewId) {
                        await MainActor.run {
                            self.selectedReviewForDetail = review
                            self.repliesNavigationState = nil // Clear the navigation state
                        }
                    }
                case .discovery(let discoveryId):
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
    
    @ViewBuilder
    private var errorView: some View {
        if let error = viewModel.error {
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 50))
                    .foregroundColor(.orange)
                
                Text("Error Loading Profile")
                    .font(.title2)
                    .fontWeight(.semibold)
                
                Text(error)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                
                Button("Try Again") {
                    Task {
                        guard let currentUserIDString = authViewModel.user?.id else { return }
                        await viewModel.loadData(for: userID, currentUserID: currentUserIDString)
                    }
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
        } else {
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
    }
    

}

// MARK: - User Profile Header (matches ProfileHeaderView exactly)
struct UserProfileHeaderView: View {
    let user: Profile
    @ObservedObject var viewModel: UserProfileViewModel
    let userID: UUID
    @Binding var activeSheet: UserProfileView.ActiveSheet?
    @EnvironmentObject var authViewModel: AuthViewModel
    let isUserBlocked: Bool
    let onBlockAction: () -> Void
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Profile image and name/username - Twitter style layout
            HStack(alignment: .top, spacing: 16) {
                // Profile image
                profileImage
                    .environmentObject(viewModel)
                    .environmentObject(authViewModel)
                    .onChange(of: user.avatarURL) { _, newAvatarUrl in
                        // Aggressively preload avatar when it changes
                        if let newAvatarUrl = newAvatarUrl, !newAvatarUrl.isEmpty {

                        }
                    }
                
                VStack(alignment: .leading, spacing: 2) {
                    // Display name and username
                    VStack(alignment: .leading, spacing: 2) {
                        Text(user.displayName ?? user.username ?? "Unknown")
                            .appTextStyle(.sectionTitle)
                            .appForeground(AppColors.primary)
                        
                        if let username = user.username {
                            Text("@\(username)")
                                .appTextStyle(.secondary)
                                .foregroundColor(.gray)
                        }
                    }
                }
                
                Spacer()
                
                // Follow/Unfollow button or Share Profile button
                if viewModel.relationshipStatus != .isSelf {
                    relationshipButton
                } else {
                    shareProfileButton
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            
            // Bio and website links - below profile pic, left aligned
            VStack(alignment: .leading, spacing: 4) {
                // Bio
                if let bio = user.bio, !bio.isEmpty {
                    Text(bio)
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .lineLimit(nil)
                        .multilineTextAlignment(.leading)
                        .redacted(reason: viewModel.isLoading ? .placeholder : [])
                } else if viewModel.isLoading {
                    Text("Loading bio information...")
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .redacted(reason: .placeholder)
                }
                
                // Website links
                if let websiteLinks = user.website_links, !websiteLinks.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(websiteLinks.prefix(1), id: \.self) { website in
                            let displayText = website.hasPrefix("http") ? 
                                String(website.dropFirst(website.hasPrefix("https://") ? 8 : 7)) : website
                            let urlString = website.hasPrefix("http") ? website : "https://\(website)"
                            if let url = URL(string: urlString) {
                                Link(destination: url) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "link")
                                            .appTextStyle(.caption)
                                            .foregroundColor(.blue)
                                        Text(displayText)
                                            .appTextStyle(.secondary)
                                            .foregroundColor(.blue)
                                    }
                                }
                            } else {
                                HStack(spacing: 4) {
                                    Image(systemName: "link")
                                        .appTextStyle(.caption)
                                        .foregroundColor(.blue)
                                    Text(displayText)
                                        .appTextStyle(.secondary)
                                        .foregroundColor(.blue)
                                }
                            }
                        }
                    }
                }

                // Ratings histogram (between bio and followers/following)
                if otherUserRatingsSummary.totalRatings > 0 {
                    RatingHistogramView(
                        averageRating: otherUserRatingsSummary.average,
                        totalRatings: otherUserRatingsSummary.totalRatings,
                        ratingDistribution: otherUserRatingsSummary.distribution
                    )
                    .padding(.top, 8)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
        }
    }

    // MARK: - Ratings Summary for other user
    private var otherUserRatingsSummary: (average: Double, totalRatings: Int, distribution: [Double: Int]) {
        let favorites = viewModel.userFavorites
        let ratings: [Double] = favorites.compactMap { $0.rating }.filter { $0 > 0 }
        let total = ratings.count
        guard total > 0 else { return (0, 0, [:]) }

        let average = ratings.reduce(0, +) / Double(total)
        var distribution: [Double: Int] = [:]
        for value in ratings {
            var bucket = (value * 2.0).rounded() / 2.0
            if bucket < 0.5 { bucket = 0.5 }
            if bucket > 5.0 { bucket = 5.0 }
            distribution[bucket, default: 0] += 1
        }
        for step in stride(from: 0.5, through: 5.0, by: 0.5) {
            if distribution[step] == nil { distribution[step] = 0 }
        }
        return (average, total, distribution)
    }
    
    @ViewBuilder
    private var relationshipButton: some View {
        let status = viewModel.relationshipStatus
        
        if status == .hasPendingRequest {
            // Show accept/decline buttons for pending follow requests
            HStack(spacing: 8) {
                Button(action: handleAcceptFollowRequest) {
                    Text("Accept")
                        .appTextStyle(.secondary)
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color.green)
                        )
                }
                
                Button(action: handleDeclineFollowRequest) {
                    Text("Decline")
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(.systemGray5))
                        )
                }
            }
        } else if status == .notFollowing, !(viewModel.user?.privacy_settings?.allow_follow_requests ?? true) {
            // User does not allow follow requests
            Text("Not Accepting Requests")
                .appTextStyle(.secondary)
                .foregroundColor(.primary)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(.systemGray6))
                )
        } else {
            // Regular follow/unfollow/pending button
            Button(action: {
                handleRelationshipAction(for: status)
            }) {
                Text(relationshipButtonText(for: status))
                    .appTextStyle(.secondary)
                    .foregroundColor(relationshipButtonForegroundColor(for: status))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(relationshipButtonBackgroundColor(for: status))
                    )
            }
        }
    }
    
    @ViewBuilder
    private var shareProfileButton: some View {
        Button(action: {
            shareProfile()
        }) {
            Text("Share Profile")
                .appTextStyle(.secondary)
                .foregroundColor(.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(.systemGray6))
                )
        }
    }
    
    // MARK: - Profile Image
    private var profileImage: some View {
        ProfileAvatar(
            avatarUrl: user.avatarURL,
            size: 72,
            enablePreview: true,
            allowEdit: false,
            showNewMusicIndicator: false,
            userId: user.id,
            isCurrentUser: false
        )
    }
    
    private func handleRelationshipAction(for status: RelationshipStatus) {
        Task {
            switch status {
            case .notFollowing:
                await viewModel.followUser(targetUserID: userID)
            case .following, .pending:
                await viewModel.unfollowUser(targetUserID: userID)
            case .isSelf, .hasPendingRequest:
                break // No action
            }
        }
    }
    
    private func handleAcceptFollowRequest() {
        Task {
            do {
                try await RelationshipService.shared.acceptFollowRequest(from: userID)
                // Refresh the relationship status
                await viewModel.loadRelationshipStatus(for: userID)
            } catch {
                // Error accepting follow request
            }
        }
    }
    
    private func handleDeclineFollowRequest() {
        Task {
            do {
                try await RelationshipService.shared.declineFollowRequest(from: userID)
                // Refresh the relationship status
                await viewModel.loadRelationshipStatus(for: userID)
            } catch {
                // Error declining follow request
            }
        }
    }
    
    private func relationshipButtonText(for status: RelationshipStatus) -> String {
        switch status {
        case .notFollowing: return "Follow"
        case .following: return "Following"
        case .pending: return "Pending"
        case .isSelf: return ""
        case .hasPendingRequest: return "Pending"
        }
    }
    
    private func relationshipButtonBackgroundColor(for status: RelationshipStatus) -> Color {
        switch status {
        case .notFollowing: return .blue
        case .following, .pending: return Color(.systemGray6)
        case .isSelf: return .clear
        case .hasPendingRequest: return Color(.systemGray6)
        }
    }
    
    private func relationshipButtonForegroundColor(for status: RelationshipStatus) -> Color {
        switch status {
        case .notFollowing: return .white
        case .following, .pending: return .primary
        case .isSelf: return .clear
        case .hasPendingRequest: return .primary
        }
    }
    
    private func shareProfile() {
        let profileUrl = "https://snaremusic.app/user/\(user.id)"
        let shareText = "Check out @\(user.username ?? "this user")'s music profile on Snare!"
        
        let activityVC = UIActivityViewController(
            activityItems: [shareText, profileUrl],
            applicationActivities: nil
        )
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(activityVC, animated: true)
        }
    }
}

// MARK: - User Content Views (Read-only versions)

struct UserListensWrappedView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @State private var showSongsHistory = false
    @State private var showAlbumsHistory = false
    @State private var showArtistsHistory = false
    @State private var currentPage = 0
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedAlbumForDetail: Album? = nil
    @State private var selectedArtistForDetail: String? = nil
    
    var body: some View {
        VStack(spacing: 0) {
            horizontalScrollContent
            pageIndicators
        }

        .onAppear {
            Task {
                // Only update filters, don't fetch data again since it's already loaded by parent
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
        .fullScreenCover(item: $selectedSongForDetail) { song in
            NavigationView {
                NewSongDetailView(song: song)
            }
        }
        .fullScreenCover(item: $selectedAlbumForDetail) { album in
            NavigationView {
                AlbumDetailView(album: album)
            }
        }
        .fullScreenCover(item: $selectedArtistForDetail) { artist in
            NavigationView {
                ArtistDetailView(artistName: artist)
            }
        }
    }
    
    @ViewBuilder
    private var horizontalScrollContent: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    artistsSection
                    songsSection
                    albumsSection
                }
            }
            .coordinateSpace(name: "scroll")
            .scrollTargetBehavior(.paging)
        }
    }
    
    @ViewBuilder
    private var artistsSection: some View {
        Group {
            if viewModel.isLoading {
                LoadingPlaceholderSection(title: "Top Artists")
            } else {
                TopMusicSection(
                    title: "Top Artists",
                    items: Array(viewModel.artistDisplayItems.prefix(5)),
                    onSeeMore: { showArtistsHistory = true },
                    onItemTapped: { item in
                        if let artistItem = item as? ArtistDisplayItem {
                            selectedArtistForDetail = artistItem.artistName
                        } else {
                        }
                    }
                )
            }
        }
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
    }
    
    @ViewBuilder
    private var songsSection: some View {
        Group {
            if viewModel.isLoading {
                LoadingPlaceholderSection(title: "Top Songs")
            } else {
                TopMusicSection(
                    title: "Top Songs",
                    items: Array(viewModel.songDisplayItems.prefix(5)),
                    onSeeMore: { showSongsHistory = true },
                    onItemTapped: { item in
                        if let songItem = item as? SongDisplayItem {
                            selectedSongForDetail = songItem.song
                        } else {
                        }
                    }
                )
            }
        }
        .id("songs")
    }
    
    @ViewBuilder
    private var albumsSection: some View {
        Group {
            if viewModel.isLoading {
                LoadingPlaceholderSection(title: "Top Albums")
            } else {
                TopMusicSection(
                    title: "Top Albums",
                    items: Array(viewModel.albumDisplayItems.prefix(5)),
                    onSeeMore: { showAlbumsHistory = true },
                    onItemTapped: { item in
                        if let albumItem = item as? AlbumDisplayItem {
                            let album = Album(
                                id: UUID(),
                                title: albumItem.albumName,
                                artist: albumItem.artistName,
                                artworkUrl: albumItem.albumArtUrl,
                                releaseDate: nil,
                                totalTracks: nil,
                                genres: nil,
                                createdAt: Date(),
                                appleMusicId: nil,
                                spotifyId: nil,
                                previewUrl: nil,
                                externalUrls: nil
                            )
                            selectedAlbumForDetail = album
                        } else {
                        }
                    }
                )
            }
        }
        .id("albums")
    }
    
    @ViewBuilder
    private var pageIndicators: some View {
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
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
    

}

struct UserUnifiedReviewsView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @ObservedObject var viewModel: UserProfileViewModel
    @State private var showMediaDetail = false
    @State private var selectedMediaDetail: MediaDetailView.MediaType?
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedReviewForDetail: UserFavorite? = nil
    
    private var combinedReviews: [UserFavorite] {
        return viewModel.userFavorites
    }
    
    var body: some View {
        VStack(spacing: 0) {
            if combinedReviews.isEmpty {
                UserEmptyReviewsView()
            } else {
                // Grid Layout for Reviews (3 columns Instagram style)
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 0),
                    GridItem(.flexible(), spacing: 0),
                    GridItem(.flexible(), spacing: 0)
                ], spacing: 0) {
                    ForEach(combinedReviews) { review in
                        UserReviewGridCard(review: review)
                            .environmentObject(authViewModel)
                            .onTapGesture {
                                handleReviewTap(review)
                            }
                    }
                }
            }
        }
        .sheet(isPresented: $showMediaDetail) {
            if let mediaType = selectedMediaDetail {
                MediaDetailView(
                    mediaType: mediaType,
                    isOwner: false,
                    userFavorite: nil,
                    onDelete: {
                        // Not applicable for other users' profiles
                    }
                )
            }
        }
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
}

struct UserEmptyReviewsView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "star.circle")
                .appTextStyle(.display)
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text("No Reviews Yet")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("This user hasn't reviewed any music yet")
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

struct UserReviewGridCard: View {
    let review: UserFavorite
    @EnvironmentObject var authViewModel: AuthViewModel
    
    // State for artist artwork
    @State private var artistArtworkUrl: String = ""
    
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            artworkSection
            contentSection
        }
        // Force square card and full-bleed image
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
                        ArtworkView(item: .song(song))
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
                        ArtworkView(item: .song(albumSong))
                            .aspectRatio(1, contentMode: .fill)
                            .clipped()
                    } else {
                        placeholderView
                    }
                case "artist":
                    let artistName = review.artist ?? review.title ?? review.itemId
                    ArtworkView(item: .artist(name: artistName, url: artistArtworkUrl.isEmpty ? extractArtistArtworkUrlFromMetadata(review.itemMetadata) : artistArtworkUrl))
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
}

struct UserPlaylistsView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @State private var selectedPlaylist: Playlist?
    @State private var showPlaylistDetail = false
    @State private var playlistSongs: [Song] = []
    @State private var isLoadingPlaylistSongs = false
    
    var body: some View {
        VStack(spacing: 0) {
            if viewModel.playlists.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "music.note.list")
                        .appTextStyle(.display)
                        .foregroundColor(.secondary)
                    
                    VStack(spacing: 8) {
                        Text("No playlists")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        Text("This user hasn't shared any playlists yet")
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else {
                // Display playlists in a 2-column grid - exact same as current user's PlaylistsView
                VStack(alignment: .leading, spacing: 16) {
                    // Section Header - exact same as current user's PlaylistsView
                    HStack {
                        Text("Playlists")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                        
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    
                    // Add info message about Apple Music playlists if any are present
                    if viewModel.playlists.contains(where: { $0.platform == "apple_music" }) {
                        VStack(spacing: 4) {
                            HStack {
                                Image(systemName: "info.circle")
                                    .appTextStyle(.caption)
                                    .foregroundColor(.blue)
                                Text("Apple Music personal playlists need to be shared publicly to be accessible")
                                    .appTextStyle(.caption)
                                    .foregroundColor(.blue)
                                Spacer()
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 8)
                    }
                    
                    // Playlists Grid - 2 columns - exact same as current user's PlaylistsView
                    LazyVGrid(columns: [
                        GridItem(.flexible(), spacing: 12),
                        GridItem(.flexible(), spacing: 12)
                    ], spacing: 16) {
                        ForEach(viewModel.playlists, id: \.id) { playlist in
                            UserPlaylistGridCard(
                                playlist: playlist,
                                onTap: {
                                    selectedPlaylist = playlist
                                    showPlaylistDetail = true
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
        .sheet(isPresented: $showPlaylistDetail) {
            if let playlist = selectedPlaylist {
                PlaylistDetailModalView(
                    playlist: playlist,
                    songs: playlistSongs,
                    isLoading: isLoadingPlaylistSongs
                )
            }
        }
        .onChange(of: selectedPlaylist) { _, playlist in
            if let playlist = playlist {
                loadPlaylistSongs(playlist: playlist)
            }
        }
        .onAppear {
        }
    }
    
    private func loadPlaylistSongs(playlist: Playlist) {
        isLoadingPlaylistSongs = true
        playlistSongs = []
        
        Task {
            do {
                let musicServiceManager = MusicServiceManager.shared
                // Use the public playlist method for other users' playlists
                let songs = try await musicServiceManager.getPublicPlaylistTracks(playlist)
                
                // If zero songs returned (or private), fall back to cached copy
                var finalSongs = songs
                if finalSongs.isEmpty {
                    let cached = try await UserPlaylistService.shared.fetchCachedTracks(for: playlist.id)
                    if !cached.isEmpty {
                        finalSongs = cached
                    }
                }
                
                // Use whatever we ended up with
                await MainActor.run {
                    self.playlistSongs = finalSongs
                    self.isLoadingPlaylistSongs = false
                }
            } catch {
                // Try cached tracks first (await outside MainActor)
                let cached = try? await UserPlaylistService.shared.fetchCachedTracks(for: playlist.id)
                await MainActor.run {
                    self.isLoadingPlaylistSongs = false
                    if let cached = cached, !cached.isEmpty {
                        self.playlistSongs = cached
                        return
                    }
                    
                    // Provide more user-friendly error messages based on the specific error
                    let errorMessage: String
                    if error.localizedDescription.contains("private") {
                        errorMessage = "This playlist is private and cannot be accessed."
                    } else if error.localizedDescription.contains("not found") {
                        errorMessage = "This playlist is no longer available."
                    } else if error.localizedDescription.contains("not available") {
                        errorMessage = "This playlist is not available in the music catalog."
                    } else if error.localizedDescription.contains("not authorized") {
                        errorMessage = "Unable to access this playlist. It may require authentication."
                    } else if error.localizedDescription.contains("Invalid playlist ID") {
                        errorMessage = "This playlist ID is not valid."
                    } else if error.localizedDescription.contains("Apple Music playlist") && error.localizedDescription.contains("public catalog") {
                        errorMessage = "This Apple Music playlist is not publicly accessible. Personal playlists need to be shared publicly to be viewed by others."
                    } else if error.localizedDescription.contains("Apple Music playlist") && error.localizedDescription.contains("private") {
                        errorMessage = "This Apple Music playlist is private. The playlist owner needs to make it public to share it."
                    } else {
                        errorMessage = "Unable to load playlist tracks. Please try again later."
                    }
                    
                    
                    // Set an empty array to trigger the "Unable to load songs" UI
                    self.playlistSongs = []
                }
            }
        }
    }
}

struct UserPlaylistGridCard: View {
    let playlist: Playlist
    let onTap: () -> Void
    
    var body: some View {
        VStack(spacing: 8) {
            // Playlist artwork - smaller size - exact same as current user's PlaylistGridCard
            ArtworkView(item: .playlist(name: playlist.name, url: playlist.artworkUrl))
                .frame(width: 80, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            // Playlist details - exact same as current user's PlaylistGridCard
            VStack(spacing: 2) {
                Text(playlist.name)
                    .appTextStyle(.secondary)
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)

                HStack(spacing: 4) {
                    if let owner = playlist.owner {
                        Text("by \(owner)")
                            .appTextStyle(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    
                    if playlist.owner == "You" {
                        Image(systemName: "person.circle.fill")
                            .font(.system(size: 8))
                            .foregroundColor(.blue)
                    } else if !playlist.isPublic {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 8))
                            .foregroundColor(.orange)
                    }
                }
                
                Text("\(playlist.trackCount) tracks")
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture {
            onTap()
        }
    }
}

// Removed in favor of shared RepliesView
/* struct UserRepliesView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    let searchText: String
    @Binding var navigationState: RepliesNavigationState?
    let onProfileTapped: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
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
        
        // Add reposts
        items.append(contentsOf: reposts)
        
        // Add comments
        items.append(contentsOf: replies)
        
        // Add reviews
        items.append(contentsOf: reviews)
        
        // Add discoveries
        items.append(contentsOf: discoveries)
        
        // Sort by creation date (newest first)
        return items.sorted { item1, item2 in
            getCreationDate(for: item1) > getCreationDate(for: item2)
        }
    }
    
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
    
    private var filteredItems: [Codable] {
        if searchText.isEmpty {
            return allItems
        } else {
            return allItems.filter { item in
                matchesSearch(item)
            }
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
    
    var body: some View {
        VStack(spacing: 0) {
            if isLoading && replies.isEmpty && reposts.isEmpty {
                ProgressView()
                    .padding(.top, 20)
            } else if filteredItems.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "message")
                        .appTextStyle(.display)
                        .foregroundColor(.secondary)
                    
                    VStack(spacing: 8) {
                        Text("No activity yet")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        Text("This user hasn't commented or reposted anything yet")
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(filteredItems.enumerated()), id: \.offset) { index, item in
                        VStack(spacing: 0) {
                            if let repost = item as? Repost {
                                VStack(alignment: .leading, spacing: 8) {
                                    if let reposter = repost.user {
                                        // Enhanced RepostHeader with profile navigation
                                        HStack(spacing: 6) {
                                            Image(systemName: "arrow.triangle.2.circlepath")
                                                .font(.system(size: 12))
                                                .foregroundColor(.secondary)
                                            
                                            if let userId = UUID(uuidString: reposter.id) {
                                                Button(action: {
                                                    // Navigate to profile using nested fullScreenCover
                                                    onProfileTapped(userId)
                                                }) {
                                                    Text("\(reposter.displayName ?? reposter.username ?? "Someone") reposted")
                                                        .font(.caption)
                                                        .foregroundColor(.secondary)
                                                }
                                                .buttonStyle(PlainButtonStyle())
                                            } else {
                                                Text("\(reposter.displayName ?? reposter.username ?? "Someone") reposted")
                                                    .font(.caption)
                                                    .foregroundColor(.secondary)
                                            }
                                            
                                            Spacer()
                                        }
                                        .padding(.leading, 4)
                                    }
                                    switch repost.contentType {
                                    case .review:
                                        if let review = repost.content, let origProfile = review.user {
                                            FeedReviewCard(
                                                favorite: review,
                                                profile: origProfile,
                                                onUserTapped: {
                                                    // Navigate to profile using nested fullScreenCover
                                                    if let userId = UUID(uuidString: origProfile.id) {
                                                        onProfileTapped(userId)
                                                    }
                                                },
                                                onCardTapped: {
                                                    // Navigate to review detail with original author's profile
                                                    navigationState = .review(review.id.uuidString)
                                                },
                                                onAlbumArtTapped: {
                                                    // Navigate to review detail with original author's profile
                                                    navigationState = .review(review.id.uuidString)
                                                },
                                                onCommentTapped: {
                                                    // Navigate to review detail with original author's profile
                                                    navigationState = .review(review.id.uuidString)
                                                }
                                            )
                                            .background(Color.clear) // Remove card background
                                            .clipShape(Rectangle()) // Remove rounded corners
                                            .shadow(radius: 0) // Remove shadow
                                            .contentShape(Rectangle()) // Ensure the entire area is tappable
                                        }
                                    case .discovery:
                                        if let disc = repost.discovery, let origProfile = disc.user {
                                            FeedDiscoveryCompactCard(
                                                discovery: disc,
                                                profile: origProfile,
                                                onUserTapped: {
                                                    // Navigate to profile using nested fullScreenCover
                                                    if let userId = UUID(uuidString: origProfile.id) {
                                                        onProfileTapped(userId)
                                                    }
                                                },
                                                onCardTapped: {
                                                    // Navigate to discovery detail with original author's profile
                                                    navigationState = .discovery(disc.id.uuidString)
                                                },
                                                onAlbumArtTapped: {
                                                    // Navigate to discovery detail with original author's profile
                                                    navigationState = .discovery(disc.id.uuidString)
                                                }
                                            )
                                            .background(Color.clear) // Remove card background
                                            .clipShape(Rectangle()) // Remove rounded corners
                                            .shadow(radius: 0) // Remove shadow
                                            .contentShape(Rectangle()) // Ensure the entire area is tappable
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
                                                onUserTapped: {
                                                    // Navigate to profile using nested fullScreenCover
                                                    if let userId = UUID(uuidString: comment.author?.id ?? "") {
                                                        onProfileTapped(userId)
                                                    }
                                                },
                                                navigateToParent: true,
                                                avatarSize: 24
                                            )
                                            .contentShape(Rectangle()) // Ensure the entire area is tappable
                                            .onTapGesture {
                                                // Handle comment navigation manually for fullScreenCover context
                                                navigationState = .comment(comment.id, .review(id: comment.reviewId))
                                            }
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
                                                onUserTapped: {
                                                    // Navigate to profile using nested fullScreenCover
                                                    if let userId = UUID(uuidString: discoveryComment.author?.id ?? "") {
                                                        onProfileTapped(userId)
                                                    }
                                                },
                                                navigateToParent: true,
                                                avatarSize: 24
                                            )
                                            .contentShape(Rectangle()) // Ensure the entire area is tappable
                                            .onTapGesture {
                                                // Handle comment navigation manually for fullScreenCover context
                                                navigationState = .comment(discoveryComment.id, .discovery(id: parentId))
                                            }
                                        }
                                    }
                                }
                                .padding(.horizontal, 16)
                            } else if let review = item as? UserFavorite {
                                FeedReviewCard(
                                    favorite: review, 
                                    profile: viewModel.user,
                                    onUserTapped: {
                                        // Navigate to profile using nested fullScreenCover
                                        if let userId = UUID(uuidString: viewModel.user?.id ?? "") {
                                            onProfileTapped(userId)
                                        }
                                    },
                                    onCardTapped: {
                                        // Navigate to review detail
                                        navigationState = .review(review.id.uuidString)
                                    },
                                    onAlbumArtTapped: {
                                        // Navigate to review detail (same as card tap for consistency)
                                        navigationState = .review(review.id.uuidString)
                                    },
                                    onCommentTapped: {
                                        // Navigate to review detail with comment focus
                                        navigationState = .review(review.id.uuidString)
                                    }
                                )
                                .background(Color.clear) // Remove card background
                                .clipShape(Rectangle()) // Remove rounded corners
                                .shadow(radius: 0) // Remove shadow
                                .contentShape(Rectangle()) // Ensure the entire area is tappable
                                .padding(.horizontal, 16)
                            } else if let discovery = item as? Discovery {
                                FeedDiscoveryCompactCard(
                                    discovery: discovery, 
                                    profile: viewModel.user,
                                    onUserTapped: {
                                        // Navigate to profile using nested fullScreenCover
                                        if let userId = UUID(uuidString: viewModel.user?.id ?? "") {
                                            onProfileTapped(userId)
                                        }
                                    },
                                    onCardTapped: {
                                        // Navigate to discovery detail
                                        navigationState = .discovery(discovery.id.uuidString)
                                    },
                                    onAlbumArtTapped: {
                                        // Navigate to discovery detail (same as card tap for consistency)
                                        navigationState = .discovery(discovery.id.uuidString)
                                    }
                                )
                                .background(Color.clear) // Remove card background
                                .clipShape(Rectangle()) // Remove rounded corners
                                .shadow(radius: 0) // Remove shadow
                                .contentShape(Rectangle()) // Ensure the entire area is tappable
                                .padding(.horizontal, 16)
                            } else {
                                TwitterCommentRow(
                                    parent: getParentType(for: item),
                                    comment: item,
                                    onReply: { /* Handle reply if needed */ },
                                    onDelete: {
                                        Task {
                                            await loadReplies()
                                        }
                                    },
                                    onUserTapped: {
                                        // Navigate to profile using nested fullScreenCover
                                        if let reviewComment = item as? ReviewComment,
                                           let userId = UUID(uuidString: reviewComment.author?.id ?? "") {
                                            onProfileTapped(userId)
                                        } else if let discoveryComment = item as? DiscoveryComment,
                                                  let userId = UUID(uuidString: discoveryComment.author?.id ?? "") {
                                            onProfileTapped(userId)
                                        }
                                    },
                                    navigateToParent: true,
                                    avatarSize: 24
                                )
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .padding(.top, index == 0 ? 16 : 0)
                                .contentShape(Rectangle()) // Ensure the entire area is tappable
                                .onTapGesture {
                                    // Handle comment navigation manually for fullScreenCover context
                                    if let reviewComment = item as? ReviewComment {
                                        navigationState = .comment(reviewComment.id, .review(id: reviewComment.reviewId))
                                    } else if let discoveryComment = item as? DiscoveryComment {
                                        let parentId = discoveryComment.discoveryId ?? ""
                                        navigationState = .comment(discoveryComment.id, .discovery(id: parentId))
                                    }
                                }
                            }

                            if index < filteredItems.count - 1 {
                                Divider()
                                    .padding(.horizontal, 24)
                                    .padding(.vertical, 4)
                            }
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
                .padding(.top, 8)
            }
        }
        .onAppear {
            if replies.isEmpty && reposts.isEmpty && reviews.isEmpty && discoveries.isEmpty {
                loadReplies()
            }
        }
    }
    
    private func loadReplies() {
        guard !isLoading else { return }
        isLoading = true
        let start = CFAbsoluteTimeGetCurrent()
        print("[UserProfileView] loadReplies start userId=\(viewModel.user?.id ?? "nil") pageSize=\(pageSize)")
        
        Task {
            do {
                guard let userIdString = viewModel.user?.id,
                      let userId = UUID(uuidString: userIdString) else { return }
                
                // Load comments, reposts, reviews, and discoveries
                async let commentsTask = ReviewCommentService.shared.getAllUserComments(
                    userId: userId,
                    limit: pageSize,
                    offset: 0
                )
                async let repostsTask = RepostService.shared.getUserReposts(
                    userId: userId,
                    limit: pageSize,
                    offset: 0
                )
                async let discoveriesTask = DiscoveryService.shared.fetchDiscoveriesForUser(userId: userId.uuidString)
                
                let (newReplies, newReposts) = try await (commentsTask, repostsTask)
                await viewModel.fetchUserFavorites(for: userId) // This updates viewModel.userFavorites
                let newDiscoveries = try await discoveriesTask
                
                await MainActor.run {
                    self.replies = newReplies
                    self.reposts = newReposts
                    self.reviews = viewModel.userFavorites // Use the updated property
                    self.discoveries = newDiscoveries
                    self.currentPage = 1
                    self.hasMoreData = newReplies.count == pageSize || newReposts.count == pageSize
                    self.isLoading = false
                }
                let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000
                print(String(format: "[UserProfileView] loadReplies done replies=%d reposts=%d reviews=%d discoveries=%d elapsed=%.1fms", newReplies.count, newReposts.count, self.reviews.count, newDiscoveries.count, elapsedMs))
            } catch {
                await MainActor.run {
                    self.isLoading = false
                }
                let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000
                print(String(format: "[UserProfileView] loadReplies error=%@ elapsed=%.1fms", String(describing: error.localizedDescription), elapsedMs))
            }
        }
    }
    
    private func loadMoreReplies() {
        guard !isLoading && hasMoreData else { return }
        isLoading = true
        
        Task {
            do {
                guard let userIdString = viewModel.user?.id,
                      let userId = UUID(uuidString: userIdString) else { return }
                
                let newReplies = try await ReviewCommentService.shared.getAllUserComments(
                    userId: userId,
                    limit: pageSize,
                    offset: currentPage * pageSize
                )
                
                await MainActor.run {
                    self.replies.append(contentsOf: newReplies)
                    self.currentPage += 1
                    self.hasMoreData = newReplies.count == pageSize
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                }
            }
        }
    }
    
    private func getParentType(for comment: Codable) -> TwitterCommentRow.ParentType {
        if let reviewComment = comment as? ReviewComment {
            return .review(id: reviewComment.reviewId)
        } else if let discoveryComment = comment as? DiscoveryComment {
            return .discovery(id: discoveryComment.discoveryId)
        } else {
            // Fallback - should not happen
            return .review(id: "")
        }
    }
} */

// NOTE: Former UserRepliesView helpers removed; using shared RepliesView now.

// MARK: - Improved Comment Row
struct ImprovedCommentRow: View {
    enum ParentType {
        case review(id: String)
        case discovery(id: String)
    }
    
    let parent: ParentType
    let comment: Codable
    let onReply: () -> Void
    let onDelete: () -> Void
    
    @State private var showActionSheet = false
    @State private var showReportSheet = false
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var isLoadingLike = false
    @State private var navigateToParentContent = false
    @State private var commentCount = 0
    
    @EnvironmentObject private var authViewModel: AuthViewModel
    private var reviewCommentService = ReviewCommentService.shared
    private var discoveryCommentService = DiscoveryCommentService.shared
    
    // Computed properties
    private var commentId: UUID? {
        if let reviewComment = comment as? ReviewComment { return reviewComment.id }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.id }
        return nil
    }
    
    private var author: Profile? {
        if let reviewComment = comment as? ReviewComment { return reviewComment.author }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.author }
        return nil
    }
    
    private var content: String {
        if let reviewComment = comment as? ReviewComment { return reviewComment.content }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.content }
        return ""
    }
    
    private var createdAt: Date {
        if let reviewComment = comment as? ReviewComment { return reviewComment.createdAt }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.createdAt }
        return Date()
    }
    
    private var authorId: UUID? {
        if let reviewComment = comment as? ReviewComment { return reviewComment.authorId }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.authorId }
        return nil
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                // Profile Avatar - using smallTappable for consistency with TwitterCommentRow
                ProfileAvatar.smallTappable(
                    avatarUrl: author?.avatar_url,
                    authorId: authorId
                )
                
                // Main content - structured like TwitterCommentRow
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            // Header with name and timestamp - consistent with TwitterCommentRow
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                if let author = author, let authorId = authorId {
                                    NavigationLink(destination: ProfileNavigationHelper.profileView(for: authorId, showCustomNavBar: true)) {
                                        Text(author.displayName ?? author.username ?? "Unknown")
                                            .appTextStyle(.secondary)
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                } else {
                                    Text(author?.displayName ?? author?.username ?? "Unknown")
                                        .appTextStyle(.secondary)
                                }
                                Text(timeAgoString(from: createdAt))
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.secondary)
                            }
                            
                            // Comment text - using default text styling for consistency
                            Text(content)
                                .foregroundColor(.primary)
                                .lineLimit(nil)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        
                        // Three-dot menu button - consistent with TwitterCommentRow
                        Button(action: { showActionSheet = true }) {
                            Image(systemName: "ellipsis")
                                .appTextStyle(.secondary)
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 4)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    
                    // Action buttons - styled like TwitterCommentRow
                    HStack(spacing: 0) {
                        // Reply button
                        Button(action: onReply) {
                            HStack(spacing: 6) {
                                Image(systemName: "message")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.secondary)
                                if commentCount > 0 {
                                    Text("\(commentCount)")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(.trailing, 14)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        // Like button
                        Button(action: toggleLike) {
                            HStack(spacing: 6) {
                                Image(systemName: isLiked ? "heart.fill" : "heart")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(isLiked ? .red : .secondary)
                                if likeCount > 0 {
                                    Text("\(likeCount)")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(isLiked ? .red : .secondary)
                                }
                            }
                            .padding(.leading, 14)
                            .padding(.trailing, 14)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .disabled(isLoadingLike)
                        
                        Spacer()
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                navigateToParentContent = true
            }
            .padding(.vertical, 2)
        }
        .onAppear(perform: loadSocialCounts)
        .confirmationDialog("Options", isPresented: $showActionSheet, titleVisibility: .hidden) {
            if isCurrentUserComment {
                Button("Delete", role: .destructive, action: deleteComment)
            } else {
                Button("Report", action: { showReportSheet = true })
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showReportSheet) {
            ReportCommentSheet(
                comment: comment,
                parentType: {
                    switch parent {
                    case .review(let id): return .review(id: id)
                    case .discovery(let id): return .discovery(id: id)
                    }
                }(),
                onDismiss: {
                    showReportSheet = false
                }
            )
        }
    }
    
    private var isCurrentUserComment: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id.uuidString, let authorId = authorId else {
            return false
        }
        // Convert both to lowercase strings for case-insensitive comparison
        let currentUserIdLower = currentUserId.lowercased()
        let authorIdLower = authorId.uuidString.lowercased()
        return currentUserIdLower == authorIdLower
    }
    
    // Use a static set to track comments being deleted to prevent duplicates
    private static var deletingComments = Set<UUID>()
    
    private func deleteComment() {
        guard let commentId = commentId else { return }
        
        guard !Self.deletingComments.contains(commentId) else {
            return
        }
        
        Self.deletingComments.insert(commentId)
        
        Task {
            do {
                switch parent {
                case .review:
                    try await reviewCommentService.deleteComment(commentId: commentId)
                case .discovery:
                    try await discoveryCommentService.deleteComment(commentId: commentId)
                }
                await MainActor.run {
                    onDelete()
                    // Remove from deleting set after successful deletion
                    Self.deletingComments.remove(commentId)
                }
            } catch {
                await MainActor.run {
                    // Remove from deleting set on error
                    Self.deletingComments.remove(commentId)
                }
            }
        }
    }
    
    private func toggleLike() {
        guard let commentId = commentId, !isLoadingLike else { return }
        isLoadingLike = true
        
        Task {
            do {
                switch parent {
                case .review:
                    if isLiked {
                        try await reviewCommentService.unlikeComment(commentId)
                    } else {
                        try await reviewCommentService.likeComment(commentId)
                    }
                    isLiked = try await reviewCommentService.hasLikedComment(commentId) ?? false
                case .discovery:
                    if isLiked {
                        try await discoveryCommentService.unlikeComment(commentId)
                    } else {
                        try await discoveryCommentService.likeComment(commentId)
                    }
                    isLiked = try await discoveryCommentService.hasLikedComment(commentId) ?? false
                }
                
                let count = try await getLikeCount()
                
                await MainActor.run {
                    self.isLiked = isLiked
                    self.likeCount = count
                    self.isLoadingLike = false
                }
            } catch {
                await MainActor.run { isLoadingLike = false }
            }
        }
    }
    
    private func getLikeCount() async throws -> Int {
        guard let id = commentId else { return 0 }
        switch parent {
        case .review:
            return try await reviewCommentService.getLikeCount(for: id) ?? 0
        case .discovery:
            return try await discoveryCommentService.getLikeCount(for: id) ?? 0
        }
    }
    
    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    private func loadSocialCounts() {
        Task {
            await loadLikeState()
            await loadCommentCount()
        }
    }
    
    private func loadLikeState() {
        Task {
            do {
                guard let id = commentId else { return }
                let liked: Bool
                let count: Int

                switch parent {
                case .review:
                    async let likedResultOpt = reviewCommentService.hasLikedComment(id)
                    async let countResultOpt = reviewCommentService.getLikeCount(for: id)
                    let likedTemp = await (try likedResultOpt) ?? false
                    let countTemp = await (try countResultOpt) ?? 0
                    liked = likedTemp
                    count = countTemp
                case .discovery:
                    async let likedResultOpt = discoveryCommentService.hasLikedComment(id)
                    async let countResultOpt = discoveryCommentService.getLikeCount(for: id)
                    let likedTemp = await (try likedResultOpt) ?? false
                    let countTemp = await (try countResultOpt) ?? 0
                    liked = likedTemp
                    count = countTemp
                }

                await MainActor.run {
                    self.isLiked = liked
                    self.likeCount = count
                }
            } catch {
                // Error loading like state
            }
        }
    }
    
    private func loadCommentCount() {
        Task {
            guard let id = commentId else { return }
            do {
                let count: Int
                switch parent {
                case .review:
                    count = try await reviewCommentService.getReplyCount(for: id)
                case .discovery:
                    count = try await discoveryCommentService.getReplyCount(for: id)
                }
                await MainActor.run { self.commentCount = count }
            } catch {
                await MainActor.run { self.commentCount = 0 }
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
    
    let possibleKeys = ["artworkUrl", "albumArtUrl", "artwork_url", "album_art_url", "imageUrl", "image_url"]
    
    for key in possibleKeys {
        if let url = metadata[key] as? String, !url.isEmpty {
            return url
        }
    }
    
    return ""
}



struct UserRecentlyPlayedView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedSong: Song? = nil
    @State private var showActionDialog = false
    @State private var showReviewModal = false
    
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
                        
                        Text("Latest music activity")
                            .appTextStyle(.body)
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 20)
                    
                    // Content
                    if viewModel.listeningHistory.isEmpty {
                        VStack(spacing: 24) {
                            Image(systemName: "music.note.list")
                                .appTextStyle(.display)
                                .foregroundColor(.secondary)
                            
                            VStack(spacing: 8) {
                                Text("No recent activity")
                                    .appTextStyle(.headline)
                                    .foregroundColor(.primary)
                                
                                Text("This user's listening activity will appear here")
                                    .appTextStyle(.body)
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                ForEach(uniqueRecentHistory(from: viewModel.listeningHistory, limit: 30)) { entry in
                                    if let song = entry.song {
                                        UserRecentlyPlayedRow(
                                            song: song, 
                                            timestamp: entry.timestamp, 
                                            index: 0,
                                            onArtworkTap: {
                                                selectedSongForDetail = song
                                            },
                                            onCardTap: {
                                                selectedSong = song
                                                showActionDialog = true
                                            }
                                        )
                                        .padding(.horizontal, 20)
                                    }
                                }
                            }
                            .padding(.vertical, 20)
                        }
                        .refreshable {
                            // Refresh listening history
                            Task {
                                let userIdString = viewModel.user?.id ?? ""
                                let userUUID = UUID(uuidString: userIdString) ?? UUID()
                                await viewModel.fetchListeningHistory(for: userUUID)
                            }
                        }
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
                        // Review was added successfully
                    }
                )
            }
        }
        .confirmationDialog("What would you like to do?", isPresented: $showActionDialog, titleVisibility: .visible) {
            Button("Review Song") { showReviewModal = true }
            Button("Cancel", role: .cancel) { }
        }
    }
    
    // Dedupe recent plays by song, newest-first, limit to match RecentPlaysSheet
    private func uniqueRecentHistory(from history: [ListeningHistory], limit: Int) -> [ListeningHistory] {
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
}

struct UserRecentlyPlayedRow: View {
    let song: Song
    let timestamp: Date
    let index: Int
    let onArtworkTap: () -> Void
    let onCardTap: () -> Void
    
    var body: some View {
        HStack(spacing: 16) {
            // Song artwork
            ArtworkView(item: .song(song))
                .frame(width: 56, height: 56)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
            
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
                
                Text(formatTimestamp(timestamp))
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: Color.primary.opacity(0.1), radius: 8, x: 0, y: 2)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onArtworkTap()
        }
        .onLongPressGesture {
            onCardTap()
        }
    }
    
    private func formatTimestamp(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

struct UserProfileView_Previews: PreviewProvider {
    static var previews: some View {
        UserProfileView(userID: UUID())
            .environmentObject(AuthViewModel())
    }
}



