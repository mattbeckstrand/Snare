import SwiftUI

struct UserProfileView: View {
    let userID: UUID
    /// Determines whether to show the custom navigation bar (with "Back" button) that this view normally embeds.
    /// When the view is pushed inside an existing NavigationStack (e.g. via NavigationLink) this should be set to `false`
    /// to prevent a second navigation bar appearing. Default is `true` so existing call-sites remain unchanged.
    var showCustomNavBar: Bool = true
    @StateObject private var viewModel = UserProfileViewModel()
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    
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

    // New: Interactive stats tab (matching ProfileView)
    enum ProfileTab: String, CaseIterable {
        case listens = "Listens"
        case reviews = "Reviews"
        case playlists = "Playlists"
        case replies = "Replies"
    }
    @State private var selectedProfileTab: ProfileTab = .listens

    // MARK: - ActiveSheet Enum
    enum ActiveSheet: Identifiable {
        case followers, following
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
        return viewModel.userFavorites.count
    }
    
    // Helper: tab number
    private func tabNumber(for tab: ProfileTab) -> String {
        if viewModel.isLoading {
            return "—"
        }
        
        switch tab {
        case .listens:
            if viewModel.isLoading {
                return "—"
            }
            let count = totalListensCount
            if count == 0 {
                return "—"
            }
            return "\(count)"
        case .reviews:
            return "\(reviewsCount)"
        case .playlists:
            return "\(viewModel.playlists.count)"
        case .replies:
            return "\(viewModel.replyCount)"
        }
    }
    
    // Helper: get connected platforms
    private func getConnectedPlatforms() -> [String] {
        var platforms: [String] = []
        
        print("[DEBUG] UserProfileView: Processing \(viewModel.platformConnections.count) platform connections")
        
        for connection in viewModel.platformConnections {
            // Platform connections are already filtered for active in ViewModel
            if let platform = connection.platform {
                platforms.append(platform.name)
                print("[DEBUG] UserProfileView: Added platform from platform object: \(platform.name)")
            } else {
                // Fallback to platform ID matching
                if connection.platformId.uuidString == "b715612c-4085-45a6-9894-83c77448d6e5" {
                    platforms.append("Spotify")
                    print("[DEBUG] UserProfileView: Added Spotify from platform ID")
                } else if connection.platformId.uuidString == "245d86e8-4d9a-4e6b-8c6c-551b3830f4af" {
                    platforms.append("Apple Music")
                    print("[DEBUG] UserProfileView: Added Apple Music from platform ID")
                }
            }
        }
        
        print("[DEBUG] UserProfileView: Final platforms array: \(platforms)")
        return platforms
    }
    
    // Helper: get platform logo view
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
                .foregroundColor(.spotifyGreen)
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
    
    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()
            
            if viewModel.isLoading {
                ProgressView("Loading...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let user = viewModel.user {
                mainContentView(for: user)
            } else {
                errorView
            }
        }
        .navigationBarHidden(!showCustomNavBar)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(showCustomNavBar)
        .sheet(item: $activeSheet) { sheet in
            UserProfileSheetManager(
                sheet: sheet,
                viewModel: viewModel
            )
            .environmentObject(authViewModel)
        }
        .sheet(isPresented: Binding(get: { activeSheet == .recentlyPlayed }, set: { if !$0 { activeSheet = nil } })) {
            RecentlyPlayedViewWrapper(viewModel: viewModel)
        }
        .sheet(item: $selectedSongForDetail) { song in
            NewSongDetailView(song: song)
        }
        .task {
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
            
            await viewModel.loadData(for: userID, currentUserID: currentUserIDString)
        }
        .preferredColorScheme(.light)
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
            UserProfileHeaderView(
                user: user,
                viewModel: viewModel,
                userID: userID,
                activeSheet: $activeSheet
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
            if showCustomNavBar {
                customNavigationBar
            }
            
            ScrollView {
                LazyVStack(spacing: 0) {
                    UserProfileHeaderView(
                        user: user,
                        viewModel: viewModel,
                        userID: userID,
                        activeSheet: $activeSheet
                    )

                    Spacer().frame(height: 8)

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
            Button(action: {
                dismiss()
            }) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .medium))
                    Text("Back")
                        .font(.system(size: 16, weight: .medium))
                }
                .foregroundColor(.blue)
            }
            .padding(.leading, 20)
            
            Spacer()
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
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
            
            if !getConnectedPlatforms().isEmpty {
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
    
    @ViewBuilder
    private var listensContextButtons: some View {
        HStack {
            followersFollowingButtons
            
            if !getConnectedPlatforms().isEmpty {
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
    
    @ViewBuilder
    private var playlistsContextButtons: some View {
        HStack {
            followersFollowingButtons
            
            if !getConnectedPlatforms().isEmpty {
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
    
    @ViewBuilder
    private var repliesContextButtons: some View {
        HStack {
            followersFollowingButtons
            
            if !getConnectedPlatforms().isEmpty {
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
    
    @ViewBuilder
    private var followersFollowingButtons: some View {
        HStack(spacing: 16) {
            Button(action: { activeSheet = .followers }) {
                HStack(spacing: 4) {
                    Text("\(viewModel.followers.count)")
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
                    Text("\(viewModel.following.count)")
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
    
    @ViewBuilder
    private var tabBarView: some View {
        HStack(spacing: 0) {
            ForEach(ProfileTab.allCases, id: \.self) { tab in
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
                        // Show number above label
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
    
    @ViewBuilder
    private var searchBarView: some View {
        if selectedProfileTab == .replies && showRepliesSearch {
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
    }
    
    @ViewBuilder
    private var mainTabContentView: some View {
        Group {
            if selectedProfileTab == .listens {
                UserListensWrappedView(viewModel: viewModel)
                    .padding(.top, 8)
            } else if selectedProfileTab == .reviews {
                UserUnifiedReviewsView(viewModel: viewModel)
            } else if selectedProfileTab == .playlists {
                UserPlaylistsView(viewModel: viewModel)
                    .padding(.top, 8)
            } else if selectedProfileTab == .replies {
                UserRepliesView(viewModel: viewModel, searchText: repliesSearchText)
                    .padding(.top, 8)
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
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Profile image and name/username - Twitter style layout
            HStack(alignment: .top, spacing: 16) {
                // Profile image
                profileImage
                    .frame(width: 72, height: 72)
                    .clipShape(Circle())
                
                VStack(alignment: .leading, spacing: 2) {
                    // Display name and username
                    VStack(alignment: .leading, spacing: 2) {
                        Text(user.displayName ?? user.username ?? "Unknown")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.black)
                            .redacted(reason: viewModel.isLoading ? .placeholder : [])
                        
                        if let username = user.username {
                            Text("@\(username)")
                                .font(.system(size: 15, weight: .regular))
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
            .padding(.top, 12)
            
            // Bio and website links - below profile pic, left aligned
            VStack(alignment: .leading, spacing: 8) {
                // Bio
                if let bio = user.bio, !bio.isEmpty {
                    Text(bio)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(.black)
                        .lineLimit(nil)
                        .multilineTextAlignment(.leading)
                        .redacted(reason: viewModel.isLoading ? .placeholder : [])
                } else if viewModel.isLoading {
                    Text("Loading bio information...")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(.black)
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
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(.blue)
                                        Text(displayText)
                                            .font(.system(size: 15, weight: .regular))
                                            .foregroundColor(.blue)
                                    }
                                }
                            } else {
                                HStack(spacing: 4) {
                                    Image(systemName: "link")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.blue)
                                    Text(displayText)
                                        .font(.system(size: 15, weight: .regular))
                                        .foregroundColor(.blue)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }
    
    @ViewBuilder
    private var relationshipButton: some View {
        let status = viewModel.relationshipStatus
        
        if status == .notFollowing, !(viewModel.user?.privacy_settings?.allow_follow_requests ?? true) {
            // User does not allow follow requests
            Text("Not Accepting Requests")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.black)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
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
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(relationshipButtonForegroundColor(for: status))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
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
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.black)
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
        Group {
            if let avatarURLString = user.avatarURL,
               let avatarURL = URL(string: avatarURLString) {
                AsyncImage(url: avatarURL) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                            .frame(width: 72, height: 72)
                            .background(Color(.systemGray6))
                            .clipShape(Circle())
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 72, height: 72)
                            .clipShape(Circle())
                    case .failure:
                        Image(systemName: "person.circle.fill")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .foregroundColor(.gray)
                            .frame(width: 72, height: 72)
                    @unknown default:
                        Image(systemName: "person.circle.fill")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .foregroundColor(.gray)
                            .frame(width: 72, height: 72)
                    }
                }
            } else {
                Image(systemName: "person.circle.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(.gray)
                    .frame(width: 72, height: 72)
            }
        }
    }
    
    private func handleRelationshipAction(for status: RelationshipStatus) {
        Task {
            switch status {
            case .notFollowing:
                await viewModel.followUser(targetUserID: userID)
            case .following, .pending:
                await viewModel.unfollowUser(targetUserID: userID)
            case .isSelf:
                break // No action
            }
        }
    }
    
    private func relationshipButtonText(for status: RelationshipStatus) -> String {
        switch status {
        case .notFollowing: return "Follow"
        case .following: return "Following"
        case .pending: return "Pending"
        case .isSelf: return ""
        }
    }
    
    private func relationshipButtonBackgroundColor(for status: RelationshipStatus) -> Color {
        switch status {
        case .notFollowing: return .blue
        case .following, .pending: return Color(.systemGray6)
        case .isSelf: return .clear
        }
    }
    
    private func relationshipButtonForegroundColor(for status: RelationshipStatus) -> Color {
        switch status {
        case .notFollowing: return .white
        case .following, .pending: return .black
        case .isSelf: return .clear
        }
    }
    
    private func shareProfile() {
        guard let username = user.username else { return }
        
        let profileUrl = "https://snare.app/profile/\(username)"
        let shareText = "Check out @\(username)'s music profile on Snare!"
        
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
    @State private var showFullStats = false
    
    var body: some View {
        // Use the ListensWrappedViewWrapper from UnifiedProfileView
        ListensWrappedViewWrapper(viewModel: viewModel)
    }
}

// MARK: - Top Items Row Views

struct TopArtistRow: View {
    let artist: ArtistDisplayItem
    let rank: Int
    
    var body: some View {
        HStack(spacing: 12) {
            // Rank circle
            ZStack {
                Circle()
                    .fill(rankColor)
                    .frame(width: 32, height: 32)
                
                Text("\(rank)")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
            }
            
            // Artist info
            VStack(alignment: .leading, spacing: 2) {
                Text(artist.artistName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                if !artist.topSong.isEmpty {
                    Text(artist.topSong)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            
            Spacer()
            
            // Play count
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(artist.playCount)")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("plays")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemGray6))
        )
    }
    
    private var rankColor: Color {
        switch rank {
        case 1: return Color(hex: "#FFD700") // Gold
        case 2: return Color(hex: "#C0C0C0") // Silver
        case 3: return Color(hex: "#CD7F32") // Bronze
        default: return Color(hex: "#007AFF") // Blue
        }
    }
}

struct TopSongRow: View {
    let song: SongDisplayItem
    let rank: Int
    
    var body: some View {
        HStack(spacing: 12) {
            // Rank circle
            ZStack {
                Circle()
                    .fill(rankColor)
                    .frame(width: 32, height: 32)
                
                Text("\(rank)")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
            }
            
            // Song artwork
            if !song.song.albumArtUrl.isEmpty, let url = URL(string: song.song.albumArtUrl) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color(.systemGray5))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                        )
                }
                .frame(width: 48, height: 48)
                .cornerRadius(8)
            } else {
                Rectangle()
                    .fill(Color(.systemGray5))
                    .frame(width: 48, height: 48)
                    .cornerRadius(8)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 16))
                            .foregroundColor(.secondary)
                    )
            }
            
            // Song info
            VStack(alignment: .leading, spacing: 2) {
                Text(song.song.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(song.song.artist)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            // Play count
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(song.playCount)")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("plays")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemGray6))
        )
    }
    
    private var rankColor: Color {
        switch rank {
        case 1: return Color(hex: "#FFD700") // Gold
        case 2: return Color(hex: "#C0C0C0") // Silver
        case 3: return Color(hex: "#CD7F32") // Bronze
        default: return Color(hex: "#007AFF") // Blue
        }
    }
}

struct TopAlbumRow: View {
    let album: AlbumDisplayItem
    let rank: Int
    
    var body: some View {
        HStack(spacing: 12) {
            // Rank circle
            ZStack {
                Circle()
                    .fill(rankColor)
                    .frame(width: 32, height: 32)
                
                Text("\(rank)")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
            }
            
            // Album artwork
            if !album.albumArtUrl.isEmpty, let url = URL(string: album.albumArtUrl) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color(.systemGray5))
                        .overlay(
                            Image(systemName: "rectangle.stack")
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                        )
                }
                .frame(width: 48, height: 48)
                .cornerRadius(8)
            } else {
                Rectangle()
                    .fill(Color(.systemGray5))
                    .frame(width: 48, height: 48)
                    .cornerRadius(8)
                    .overlay(
                        Image(systemName: "rectangle.stack")
                            .font(.system(size: 16))
                            .foregroundColor(.secondary)
                    )
            }
            
            // Album info
            VStack(alignment: .leading, spacing: 2) {
                Text(album.albumName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(album.artistName)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            // Play count
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(album.playCount)")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("plays")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemGray6))
        )
    }
    
    private var rankColor: Color {
        switch rank {
        case 1: return Color(hex: "#FFD700") // Gold
        case 2: return Color(hex: "#C0C0C0") // Silver
        case 3: return Color(hex: "#CD7F32") // Bronze
        default: return Color(hex: "#007AFF") // Blue
        }
    }
}

// MARK: - Full Stats View

struct UserFullStatsView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTimePeriod: ListeningHistoryTimePeriod = .allTime
    @State private var selectedContentType: ListeningHistoryContentType = .songs
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Full Music Stats")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)
                            
                            Text("Complete listening history")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        
                        Button(action: { dismiss() }) {
                            ZStack {
                                Circle()
                                    .fill(Color(.systemGray6))
                                    .frame(width: 36, height: 36)
                                
                                Image(systemName: "xmark")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.primary)
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 20)
                    
                    // Filters
                    HStack(spacing: 16) {
                        // Time period picker
                        Menu {
                            ForEach(ListeningHistoryTimePeriod.allCases, id: \.self) { period in
                                Button(period.rawValue) {
                                    selectedTimePeriod = period
                                    viewModel.updateSelectedFilters(timePeriod: period, contentType: nil)
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Text(selectedTimePeriod.rawValue)
                                    .font(.system(size: 14, weight: .semibold))
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundColor(.primary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 20)
                                    .fill(Color(.systemGray6))
                            )
                        }
                        
                        // Content type picker
                        Menu {
                            ForEach(ListeningHistoryContentType.allCases, id: \.self) { contentType in
                                Button(contentType.rawValue) {
                                    selectedContentType = contentType
                                    viewModel.updateSelectedFilters(timePeriod: nil, contentType: contentType)
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Text(selectedContentType.rawValue)
                                    .font(.system(size: 14, weight: .semibold))
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundColor(.primary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 20)
                                    .fill(Color(.systemGray6))
                            )
                        }
                        
                        Spacer()
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                    
                    // Content
                    if viewModel.listeningHistory.isEmpty {
                        VStack(spacing: 24) {
                            Image(systemName: "music.note.list")
                                .font(.system(size: 48, weight: .light))
                                .foregroundColor(.secondary)
                            
                            VStack(spacing: 8) {
                                Text("No listening history")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundColor(.primary)
                                
                                Text("This user's listening activity will appear here")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                switch selectedContentType {
                                case .songs:
                                    ForEach(Array(viewModel.songDisplayItems.enumerated()), id: \.element.id) { index, song in
                                        FullStatsSongRow(song: song, rank: index + 1)
                                            .padding(.horizontal, 20)
                                    }
                                case .albums:
                                    ForEach(Array(viewModel.albumDisplayItems.enumerated()), id: \.element.id) { index, album in
                                        FullStatsAlbumRow(album: album, rank: index + 1)
                                            .padding(.horizontal, 20)
                                    }
                                case .artists:
                                    ForEach(Array(viewModel.artistDisplayItems.enumerated()), id: \.element.id) { index, artist in
                                        FullStatsArtistRow(artist: artist, rank: index + 1)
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
    }
}

// MARK: - Full Stats Row Views

struct FullStatsSongRow: View {
    let song: SongDisplayItem
    let rank: Int
    
    var body: some View {
        HStack(spacing: 16) {
            // Rank
            Text("\(rank)")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.primary)
                .frame(width: 30)
            
            // Song artwork
            if !song.song.albumArtUrl.isEmpty, let url = URL(string: song.song.albumArtUrl) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color(.systemGray5))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                        )
                }
                .frame(width: 56, height: 56)
                .cornerRadius(12)
            } else {
                Rectangle()
                    .fill(Color(.systemGray5))
                    .frame(width: 56, height: 56)
                    .cornerRadius(12)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 16))
                            .foregroundColor(.secondary)
                    )
            }
            
            // Song info
            VStack(alignment: .leading, spacing: 4) {
                Text(song.song.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(song.song.artist)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                Text("Last played \(formatLastPlayed(song.lastPlayed))")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Play count
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(song.playCount)")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("plays")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
    }
    
    private func formatLastPlayed(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

struct FullStatsAlbumRow: View {
    let album: AlbumDisplayItem
    let rank: Int
    
    var body: some View {
        HStack(spacing: 16) {
            // Rank
            Text("\(rank)")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.primary)
                .frame(width: 30)
            
            // Album artwork
            if !album.albumArtUrl.isEmpty, let url = URL(string: album.albumArtUrl) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color(.systemGray5))
                        .overlay(
                            Image(systemName: "rectangle.stack")
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                        )
                }
                .frame(width: 56, height: 56)
                .cornerRadius(12)
            } else {
                Rectangle()
                    .fill(Color(.systemGray5))
                    .frame(width: 56, height: 56)
                    .cornerRadius(12)
                    .overlay(
                        Image(systemName: "rectangle.stack")
                            .font(.system(size: 16))
                            .foregroundColor(.secondary)
                    )
            }
            
            // Album info
            VStack(alignment: .leading, spacing: 4) {
                Text(album.albumName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(album.artistName)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                Text("Last played \(formatLastPlayed(album.lastPlayed))")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Play count
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(album.playCount)")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("plays")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
    }
    
    private func formatLastPlayed(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

struct FullStatsArtistRow: View {
    let artist: ArtistDisplayItem
    let rank: Int
    
    var body: some View {
        HStack(spacing: 16) {
            // Rank
            Text("\(rank)")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.primary)
                .frame(width: 30)
            
            // Artist icon
            ZStack {
                Circle()
                    .fill(Color(.systemGray5))
                    .frame(width: 56, height: 56)
                
                Image(systemName: "person.circle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(.secondary)
            }
            
            // Artist info
            VStack(alignment: .leading, spacing: 4) {
                Text(artist.artistName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                if !artist.topSong.isEmpty {
                    Text("Top: \(artist.topSong)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                Text("Last played \(formatLastPlayed(artist.lastPlayed))")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Play count
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(artist.playCount)")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("plays")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
    }
    
    private func formatLastPlayed(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

struct UserUnifiedReviewsView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @State private var showMediaDetail = false
    @State private var selectedMediaDetail: MediaDetailView.MediaType?
    @State private var selectedSongForDetail: Song? = nil
    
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
        .sheet(item: $selectedSongForDetail) { song in
            NewSongDetailView(song: song)
        }
    }
    
    private func handleReviewTap(_ review: UserFavorite) {
        // Parse metadata to get artwork URL
        var albumArtUrl = ""
        if let metadataString = review.itemMetadata,
           let metadataData = metadataString.data(using: .utf8),
           let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] {
            albumArtUrl = metadata["artworkUrl"] as? String ?? metadata["albumArtUrl"] as? String ?? ""
        }
        
        // Create a Song object for navigation
        let song = Song(
            id: UUID(),
            title: review.title ?? "Unknown",
            artist: review.artist ?? "Unknown Artist",
            album: review.album ?? "Unknown Album",
            albumArtUrl: albumArtUrl,
            duration: 0,
            genre: nil,
            releaseDate: nil,
            createdAt: review.createdAt,
            spotifyId: nil,
            appleMusicId: nil,
            previewUrl: nil,
            externalUrls: nil,
            playedAt: nil,
            isrc: nil
        )
        selectedSongForDetail = song
    }
}

struct UserEmptyReviewsView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "star.circle")
                .font(.system(size: 48, weight: .light))
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text("No Reviews Yet")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("This user hasn't reviewed any music yet")
                    .font(.system(size: 14, weight: .medium))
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
    
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            artworkSection
            contentSection
        }
    }
    
    private var artworkSection: some View {
        let artworkUrl = extractArtworkUrlFromMetadata(review.itemMetadata)
        
        return ZStack(alignment: .topTrailing) {
            // Main artwork with improved handling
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
                    .aspectRatio(1, contentMode: .fill)
                    .clipped()
                } else {
                    placeholderView
                }
            }
            
            // Star rating in top-right corner - pill-shaped badge
            if let rating = review.rating, rating > 0 {
                HStack(spacing: 3) {
                    Text("\(Int(round(rating)))")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                    Image(systemName: "star.fill")
                        .font(.system(size: 11))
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
                    .font(.system(size: 16))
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
                Text(review.title ?? "Unknown")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.8), radius: 4, x: 0, y: 2)
                    .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
                
                Text(review.artist ?? "Unknown Artist")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.8), radius: 4, x: 0, y: 2)
                    .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
        }
    }
}

struct UserPlaylistsView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    
    var body: some View {
        VStack(spacing: 20) {
            if viewModel.playlists.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 48, weight: .light))
                        .foregroundColor(.secondary)
                    
                    VStack(spacing: 8) {
                        Text("No playlists")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        Text("This user hasn't shared any playlists yet")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(viewModel.playlists, id: \.id) { playlist in
                        UserPlaylistCard(playlist: playlist)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
}

struct UserPlaylistCard: View {
    let playlist: Playlist
    
    var body: some View {
        HStack(spacing: 16) {
            // Playlist artwork
            if let artworkUrl = playlist.artworkUrl, let url = URL(string: artworkUrl) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color(.systemGray5))
                        .overlay(
                            Image(systemName: "music.note.list")
                                .font(.system(size: 24))
                                .foregroundColor(.secondary)
                        )
                }
                .frame(width: 60, height: 60)
                .cornerRadius(12)
            } else {
                Image(systemName: "music.note.list")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 40, height: 40)
                    .foregroundColor(.secondary)
                    .frame(width: 60, height: 60)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(12)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(playlist.name)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text("\(playlist.trackCount) songs")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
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
}

struct UserRepliesView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    let searchText: String
    @State private var replies: [Codable] = []
    @State private var isLoading = false
    
    private var filteredReplies: [Codable] {
        if searchText.isEmpty {
            return replies
        } else {
            return replies.filter { reply in
                let content: String
                
                if let reviewComment = reply as? ReviewComment {
                    content = reviewComment.content.lowercased()
                } else if let discoveryComment = reply as? DiscoveryComment {
                    content = discoveryComment.content.lowercased()
                } else {
                    return false
                }
                
                let searchLower = searchText.lowercased()
                return content.contains(searchLower)
            }
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            if isLoading {
                ProgressView()
                    .padding(.top, 20)
            } else if filteredReplies.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "message")
                        .font(.system(size: 48, weight: .light))
                        .foregroundColor(.secondary)
                    
                    VStack(spacing: 8) {
                        Text("No comments yet")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        Text("This user hasn't commented on any reviews yet")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(filteredReplies.enumerated()), id: \.offset) { index, reply in
                        let parentType = getParentType(for: reply)
                        VStack(spacing: 0) {
                            TwitterCommentRow(
                                parent: parentType,
                                comment: reply,
                                onReply: {},
                                onDelete: {
                                    Task { await loadReplies() }
                                },
                                navigateToParent: true
                            )
                            if index < filteredReplies.count - 1 {
                                Divider()
                                    .padding(.horizontal, 16)
                            }
                        }
                    }
                }
                .padding(.horizontal, 0)
                .padding(.top, 8)
            }
        }
        .onAppear {
            loadReplies()
        }
    }
    
    private func loadReplies() {
        guard !isLoading else { return }
        isLoading = true
        
        Task {
            do {
                guard let userIdString = viewModel.user?.id,
                      let userId = UUID(uuidString: userIdString) else { return }
                
                let newReplies = try await ReviewCommentService.shared.getAllUserComments(
                    userId: userId,
                    limit: 50,
                    offset: 0
                )
                
                await MainActor.run {
                    self.replies = newReplies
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
}

extension UserRepliesView {
    private func toImprovedParentType(_ parent: TwitterCommentRow.ParentType) -> ImprovedCommentRow.ParentType {
        switch parent {
        case .review(let id): return .review(id: id)
        case .discovery(let id): return .discovery(id: id)
        }
    }
}

// MARK: - Improved Comment Row
struct ImprovedCommentRow: View {
    enum ParentType {
        case review(id: String)
        case discovery(id: String)
    }
    
    // Explicit initializer to ensure accessibility
    init(parent: ParentType, comment: Codable, onReply: @escaping () -> Void, onDelete: @escaping () -> Void) {
        self.parent = parent
        self.comment = comment
        self.onReply = onReply
        self.onDelete = onDelete
    }
    
    let parent: ParentType
    let comment: Codable
    let onReply: () -> Void
    let onDelete: () -> Void
    
    @State private var showActionSheet = false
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
    
    @ViewBuilder
    private var parentContentDestination: some View {
        switch parent {
        case .review(let reviewId):
            ParentReviewView(reviewId: reviewId)
        case .discovery(let discoveryId):
            ParentDiscoveryView(discoveryId: discoveryId)
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Programmatic navigation link for parent content
            NavigationLink(destination: parentContentDestination, isActive: $navigateToParentContent) {
                EmptyView()
            }
            
            HStack(alignment: .top, spacing: 12) {
                // Profile Avatar
                NavigationLink(destination: UserProfileView(userID: authorId ?? UUID())) {
                    ProfileAvatar.small(avatarUrl: author?.avatar_url)
                        .frame(width: 40, height: 40)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color(.systemGray5), lineWidth: 1))
                }
                .buttonStyle(PlainButtonStyle())
                
                // Main content
                VStack(alignment: .leading, spacing: 6) {
                    // Header with name, timestamp, and menu
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(author?.displayName ?? author?.username ?? "Unknown")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.primary)
                            
                            Text(timeAgoString(from: createdAt))
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                        
                        // Three-dot menu button
                        Button(action: { showActionSheet = true }) {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    
                    // Comment content
                    Text(content)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(.primary)
                        .lineLimit(nil)
                        .multilineTextAlignment(.leading)
                        .padding(.bottom, 8)
                    
                    // Action buttons
                    HStack(spacing: 24) {
                        // Reply button
                        Button(action: onReply) {
                            HStack(spacing: 6) {
                                Image(systemName: "message")
                                    .font(.system(size: 14, weight: .medium))
                                if commentCount > 0 {
                                    Text("\(commentCount)")
                                        .font(.system(size: 13, weight: .medium))
                                }
                            }
                            .foregroundColor(.secondary)
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        // Like button
                        Button(action: toggleLike) {
                            HStack(spacing: 6) {
                                Image(systemName: isLiked ? "heart.fill" : "heart")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(isLiked ? .red : .secondary)
                                if likeCount > 0 {
                                    Text("\(likeCount)")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(isLiked ? .red : .secondary)
                                }
                            }
                        }
                        .buttonStyle(PlainButtonStyle())
                        .disabled(isLoadingLike)
                        
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.systemBackground))
                    .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
            )
            .contentShape(Rectangle())
            .onTapGesture {
                navigateToParentContent = true
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .onAppear(perform: loadSocialCounts)
        .confirmationDialog("Options", isPresented: $showActionSheet, titleVisibility: .hidden) {
            if isCurrentUserComment {
                Button("Delete", role: .destructive, action: deleteComment)
            } else {
                Button("Report", action: { /* Handle report */ })
            }
            Button("Cancel", role: .cancel) {}
        }
    }
    
    private var isCurrentUserComment: Bool {
        guard let currentUserId = authViewModel.user?.id, let authorId = authorId else {
            return false
        }
        return currentUserId.lowercased() == authorId.uuidString.lowercased()
    }
    
    private func deleteComment() {
        Task {
            do {
                guard let commentId = commentId else { return }
                switch parent {
                case .review:
                    try await reviewCommentService.deleteComment(commentId: commentId)
                case .discovery:
                    try await discoveryCommentService.deleteComment(commentId: commentId)
                }
                await MainActor.run {
                    onDelete()
                }
            } catch {
                print("Error deleting comment: \(error)")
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
                print("Error loading like state: \(error)")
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
                print("Error loading comment count: \(error.localizedDescription)")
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

// MARK: - User Profile Sheet Manager
struct UserProfileSheetManager: View {
    let sheet: UserProfileView.ActiveSheet
    @ObservedObject var viewModel: UserProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        switch sheet {
        case .followers:
            FollowListView(profiles: viewModel.followers, listType: .followers)
        case .following:
            FollowListView(profiles: viewModel.following, listType: .following)
        case .listeningHistory:
            ModernListeningHistoryView(viewModel: viewModel)
        case .recentlyPlayed:
            UserRecentlyPlayedView(viewModel: viewModel)
        case .favoriteSongs, .favoriteAlbums, .favoriteArtists:
            // Legacy favorites - can be removed
            EmptyView()
        }
    }
}

struct UserRecentlyPlayedView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedSongForDetail: Song? = nil
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Recently Listened")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)
                            
                            Text("Latest music activity")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        
                        Button(action: { dismiss() }) {
                            ZStack {
                                Circle()
                                    .fill(Color(.systemGray6))
                                    .frame(width: 36, height: 36)
                                
                                Image(systemName: "xmark")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.primary)
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 20)
                    
                    // Content
                    if viewModel.listeningHistory.isEmpty {
                        VStack(spacing: 24) {
                            Image(systemName: "music.note.list")
                                .font(.system(size: 48, weight: .light))
                                .foregroundColor(.secondary)
                            
                            VStack(spacing: 8) {
                                Text("No recent activity")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundColor(.primary)
                                
                                Text("This user's listening activity will appear here")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                ForEach(Array(viewModel.listeningHistory.prefix(50).enumerated()), id: \.element.id) { index, entry in
                                    if let song = entry.song {
                                        UserRecentlyPlayedRow(song: song, timestamp: entry.timestamp, index: index)
                                            .padding(.horizontal, 20)
                                            .onTapGesture {
                                                selectedSongForDetail = song
                                            }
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
        .sheet(item: $selectedSongForDetail) { song in
            NewSongDetailView(song: song)
        }
    }
}

struct UserRecentlyPlayedRow: View {
    let song: Song
    let timestamp: Date
    let index: Int
    
    var body: some View {
        HStack(spacing: 16) {
            // Song artwork
            MusicArtworkView(song: song)
                .frame(width: 56, height: 56)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
            
            // Song info
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(song.artist)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                Text(formatTimestamp(timestamp))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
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
    
    private func formatTimestamp(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

private extension Color {
    static let spotifyGreen = Color(red: 29 / 255, green: 185 / 255, blue: 84 / 255)
}

// MARK: - Wrapper for RecentlyPlayedView to support UserProfileViewModel
struct RecentlyPlayedViewWrapper: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedSongForDetail: Song? = nil

    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Recently Listened")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)
                            Text("Latest music activity")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button(action: { dismiss() }) {
                            ZStack {
                                Circle()
                                    .fill(Color(.systemGray6))
                                    .frame(width: 36, height: 36)
                                Image(systemName: "xmark")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.primary)
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 20)

                    // Content
                    if viewModel.listeningHistory.isEmpty {
                        VStack(spacing: 24) {
                            Image(systemName: "music.note.list")
                                .font(.system(size: 48, weight: .light))
                                .foregroundColor(.secondary)
                            VStack(spacing: 8) {
                                Text("No recent activity")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundColor(.primary)
                                Text("This user's listening activity will appear here")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                ForEach(Array(viewModel.listeningHistory.prefix(50).enumerated()), id: \.element.id) { index, entry in
                                    if let song = entry.song {
                                        HStack(spacing: 16) {
                                            MusicArtworkView(song: song)
                                                .frame(width: 56, height: 56)
                                                .cornerRadius(12)
                                                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
                                                .onTapGesture { selectedSongForDetail = song }
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(song.title)
                                                    .font(.system(size: 16, weight: .semibold))
                                                    .foregroundColor(.primary)
                                                    .lineLimit(1)
                                                Text(song.artist)
                                                    .font(.system(size: 14, weight: .medium))
                                                    .foregroundColor(.secondary)
                                                    .lineLimit(1)
                                                HStack(spacing: 8) {
                                                    Text(formatTimestamp(entry.timestamp))
                                                        .font(.system(size: 12, weight: .medium))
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
                                        .padding(.horizontal, 20)
                                    }
                                }
                            }
                            .padding(.vertical, 20)
                        }
                        .refreshable {
                            let userIdString = viewModel.user?.id ?? ""
                            let userUUID = UUID(uuidString: userIdString) ?? UUID()
                            await viewModel.fetchListeningHistory(for: userUUID)
                        }
                    }
                }
            }
            .navigationBarHidden(true)
        }
        .background(
            NavigationLink(
                destination: Group {
                    if let song = selectedSongForDetail {
                        NewSongDetailView(song: song)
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
    private func formatTimestamp(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

#Preview {
    UserProfileView(userID: UUID())
        .environmentObject(AuthViewModel())
} 
