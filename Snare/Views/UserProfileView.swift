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
                // When showing custom nav bar, don't wrap in NavigationStack to prevent conflicts
                mainBodyContent
                    .navigationBarHidden(true)
                    .navigationBarBackButtonHidden(true)
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationBarTitleDisplayMode(.inline)
                    .navigationBarTitle("", displayMode: .inline)
            } else {
                // When not showing custom nav bar, wrap in NavigationStack for system navigation
                NavigationStack {
                    mainBodyContent
                        .navigationBarHidden(true)
                        .navigationBarTitleDisplayMode(.inline)
                        .navigationBarBackButtonHidden(true)
                        .toolbar(.hidden, for: .navigationBar)
                }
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
            NavigationStack {
                ReviewDetailView(favorite: review, profile: review.user, targetCommentId: nil)
                    .environmentObject(authViewModel)
            }
        }
        // Present full-screen DiscoveryDetailView when a discovery card is tapped
        .fullScreenCover(item: $activeDiscoveryForDetail) { discovery in
            NavigationStack {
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
            ReportSheet(contentType: .user(id: userID), onDismiss: { showingReportUserSheet = false })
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
                ProfileSkeleton()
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
                    .transition(.snareHintOverlay)
                    .modifier(LoadingIndicatorModifier(isLoading: isLoading))
                
                Text(tab.rawValue)
                    .appTextStyle(.footnote)
                    .foregroundColor(selectedProfileTab == tab ? .primary : .secondary)
                
                if selectedProfileTab == tab {
                    Rectangle()
                        .fill(Color.blue)
                        .frame(height: 2)
                        .padding(.top, 2)
                        .transition(.snareTabContent)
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
                    .transition(.snareTabContent)
            } else if selectedProfileTab == .reviews {
                UserUnifiedReviewsView(viewModel: viewModel)
                    .transition(.snareTabContent)
            } else if selectedProfileTab == .playlists {
                UserPlaylistsView(viewModel: viewModel)
                    .padding(.top, 4)
                    .transition(.snareTabContent)
            } else if selectedProfileTab == .replies {
                RepliesView(viewModel: viewModel,
                            searchText: repliesSearchText,
                            navigationState: $repliesNavigationState,
                            selectedReviewForDetail: $selectedReviewForDetail,
                            activeDiscoveryForDetail: $activeDiscoveryForDetail)
                    .padding(.top, 4)
                    .transition(.snareTabContent)
            }
        }
        .animation(.snareStateChange, value: selectedProfileTab)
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
        ProfileShareHelper.presentShareSheet(userId: user.id, username: user.username)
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

