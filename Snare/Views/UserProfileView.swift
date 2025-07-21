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
    @State private var selectedReviewForDetail: UserFavorite? = nil

    // New: Interactive stats tab (matching ProfileView)
    enum ProfileTab: String, CaseIterable {
        case listens = "Listens"
        case reviews = "Reviews"
        case playlists = "Playlists"
        case replies = "Replies"
    }
    // Default to showing the Listens tab so the listening history is visible when the profile loads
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
            // Always show the count, even if it's 0
            return "\(totalListensCount)"
        case .reviews:
            return "\(reviewsCount)"
        case .playlists:
            return "\(viewModel.playlists.count)"
        case .replies:
            // Always show the reply count, even if it's 0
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
                .appTextStyle(.body)
                .foregroundColor(.black)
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
        NavigationView {
            ZStack {
                Color(.systemBackground).ignoresSafeArea()
                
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
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(item: $activeSheet) { sheet in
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
        .sheet(isPresented: Binding(get: { activeSheet == .recentlyPlayed }, set: { if !$0 { activeSheet = nil } })) {
            UserRecentlyPlayedView(viewModel: viewModel)
        }
        .sheet(item: $selectedSongForDetail) { song in
            NewSongDetailView(song: song)
        }
        .fullScreenCover(item: $selectedReviewForDetail) { review in
            NavigationView {
                ReviewDetailView(favorite: review, profile: viewModel.user)
                    .environmentObject(authViewModel)
            }
        }
        .onAppear {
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
                
                await viewModel.loadData(for: userID, currentUserID: currentUserIDString)
            }
        }
        // Remove forced light mode to allow dark mode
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

                    // Reduced spacing between header and content
                    Spacer().frame(height: 4)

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
            FrostedIconButton(systemName: "chevron.left", action: { dismiss() })
                .padding(.leading, 20)
            
            Spacer()
        }
        .padding(.top, 4)
        .padding(.bottom, 8)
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
        .padding(.bottom, 4)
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
        .padding(.bottom, 4)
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
        .padding(.bottom, 4)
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
        .padding(.bottom, 4)
    }
    
    @ViewBuilder
    private var followersFollowingButtons: some View {
        HStack(spacing: 16) {
            Button(action: { activeSheet = .followers }) {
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
            
            Button(action: { activeSheet = .following }) {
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
                            .appTextStyle(.body)
                            .foregroundColor(selectedProfileTab == tab ? .primary : .secondary)
                        Text(tab.rawValue)
                            .appTextStyle(.footnote)
                            .foregroundColor(selectedProfileTab == tab ? .primary : .secondary)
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
        .padding(.top, 4)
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
                    .padding(.top, 4)
            } else if selectedProfileTab == .reviews {
                UserUnifiedReviewsView(viewModel: viewModel)
            } else if selectedProfileTab == .playlists {
                UserPlaylistsView(viewModel: viewModel)
                    .padding(.top, 4)
            } else if selectedProfileTab == .replies {
                UserRepliesView(viewModel: viewModel, searchText: repliesSearchText)
                    .padding(.top, 4)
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
                            .appTextStyle(.sectionTitle)
                            .appForeground(AppColors.primary)
                            .redacted(reason: viewModel.isLoading ? .placeholder : [])
                        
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
            VStack(alignment: .leading, spacing: 8) {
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
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
        }
    }
    
    @ViewBuilder
    private var relationshipButton: some View {
        let status = viewModel.relationshipStatus
        
        if status == .notFollowing, !(viewModel.user?.privacy_settings?.allow_follow_requests ?? true) {
            // User does not allow follow requests
            Text("Not Accepting Requests")
                .appTextStyle(.secondary)
                .foregroundColor(.primary)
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
                    .appTextStyle(.secondary)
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
        case .following, .pending: return .primary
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
                        Group {
                            if viewModel.artistDisplayItems.isEmpty {
                                LoadingPlaceholderSection(title: "Top Artists")
                            } else {
                                TopMusicSection(
                                    title: "Top Artists",
                                    items: Array(viewModel.artistDisplayItems.prefix(5)),
                                    onSeeMore: { showArtistsHistory = true }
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
                        
                        // Top Songs Section
                        TopMusicSection(
                            title: "Top Songs",
                            items: Array(viewModel.songDisplayItems.prefix(5)),
                            onSeeMore: { showSongsHistory = true }
                        )
                        .id("songs")
                        
                        // Top Albums Section
                        Group {
                            if viewModel.albumDisplayItems.isEmpty {
                                LoadingPlaceholderSection(title: "Top Albums")
                            } else {
                                TopMusicSection(
                                    title: "Top Albums",
                                    items: Array(viewModel.albumDisplayItems.prefix(5)),
                                    onSeeMore: { showAlbumsHistory = true }
                                )
                            }
                        }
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
            .padding(.top, 8)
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

// MARK: - Supporting Views
// Note: TopMusicSection and LoadingPlaceholderSection are defined in ListensWrappedView.swift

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
                    .appTextStyle(.secondary)
                    .foregroundColor(.white)
            }
            
            // Artist info
            VStack(alignment: .leading, spacing: 2) {
                Text(artist.artistName)
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                if !artist.topSong.isEmpty {
                    Text(artist.topSong)
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            
            Spacer()
            
            // Play count
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(artist.playCount)")
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                
                Text("plays")
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(color: Color.primary.opacity(0.1), radius: 4, x: 0, y: 2)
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
                    .appTextStyle(.secondary)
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
                                .appTextStyle(.body)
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
                            .appTextStyle(.body)
                            .foregroundColor(.secondary)
                    )
            }
            
            // Song info
            VStack(alignment: .leading, spacing: 2) {
                Text(song.song.title)
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(song.song.artist)
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            // Play count
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(song.playCount)")
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                
                Text("plays")
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(color: Color.primary.opacity(0.1), radius: 4, x: 0, y: 2)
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
                    .appTextStyle(.secondary)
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
                                .appTextStyle(.body)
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
                            .appTextStyle(.body)
                            .foregroundColor(.secondary)
                    )
            }
            
            // Album info
            VStack(alignment: .leading, spacing: 2) {
                Text(album.albumName)
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(album.artistName)
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            // Play count
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(album.playCount)")
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                
                Text("plays")
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(color: Color.primary.opacity(0.1), radius: 4, x: 0, y: 2)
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
                Color(.systemBackground).ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Full Music Stats")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)
                            
                            Text("Complete listening history")
                                .appTextStyle(.body)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        
                        Button(action: { dismiss() }) {
                            ZStack {
                                Circle()
                                    .fill(Color(.systemGray6))
                                    .frame(width: 36, height: 36)
                                
                                Image(systemName: "xmark")
                                    .appTextStyle(.secondary)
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
                                    .appTextStyle(.secondary)
                                Image(systemName: "chevron.down")
                                    .appTextStyle(.caption)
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
                                    .appTextStyle(.secondary)
                                Image(systemName: "chevron.down")
                                    .appTextStyle(.caption)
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
                                .appTextStyle(.display)
                                .foregroundColor(.secondary)
                            
                            VStack(spacing: 8) {
                                Text("No listening history")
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
                                .appTextStyle(.body)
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
                            .appTextStyle(.body)
                            .foregroundColor(.secondary)
                    )
            }
            
            // Song info
            VStack(alignment: .leading, spacing: 4) {
                Text(song.song.title)
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(song.song.artist)
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                Text("Last played \(formatLastPlayed(song.lastPlayed))")
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Play count
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(song.playCount)")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("plays")
                    .appTextStyle(.caption)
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
                                .appTextStyle(.body)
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
                            .appTextStyle(.body)
                            .foregroundColor(.secondary)
                    )
            }
            
            // Album info
            VStack(alignment: .leading, spacing: 4) {
                Text(album.albumName)
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(album.artistName)
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                Text("Last played \(formatLastPlayed(album.lastPlayed))")
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Play count
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(album.playCount)")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("plays")
                    .appTextStyle(.caption)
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
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                if !artist.topSong.isEmpty {
                    Text("Top: \(artist.topSong)")
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                Text("Last played \(formatLastPlayed(artist.lastPlayed))")
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Play count
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(artist.playCount)")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("plays")
                    .appTextStyle(.caption)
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
        .sheet(item: $selectedSongForDetail) { song in
            NewSongDetailView(song: song)
        }
        .fullScreenCover(item: $selectedReviewForDetail) { review in
            NavigationView {
                ReviewDetailView(favorite: review, profile: viewModel.user)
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
                Text(review.title ?? "Unknown")
                    .appTextStyle(.caption)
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
                            .foregroundColor(.black)
                        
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
            print("🔍 UserPlaylistsView: Appeared with \(viewModel.playlists.count) playlists")
            for (index, playlist) in viewModel.playlists.enumerated() {
                print("   Playlist \(index + 1): \(playlist.name)")
                print("     Platform: \(playlist.platform)")
                print("     Platform ID: \(playlist.platformId)")
                print("     Is Public: \(playlist.isPublic)")
                print("     Owner: \(playlist.owner ?? "Unknown")")
                print("     Track Count: \(playlist.trackCount)")
            }
        }
    }
    
    private func loadPlaylistSongs(playlist: Playlist) {
        print("🔍 UserPlaylistsView: Starting to load songs for playlist: \(playlist.name)")
        print("   Platform: \(playlist.platform), ID: \(playlist.platformId)")
        print("   Is Public: \(playlist.isPublic), Owner: \(playlist.owner ?? "Unknown")")
        
        isLoadingPlaylistSongs = true
        playlistSongs = []
        
        Task {
            do {
                let musicServiceManager = MusicServiceManager.shared
                // Use the public playlist method for other users' playlists
                print("🔍 UserPlaylistsView: Calling getPublicPlaylistTracks...")
                let songs = try await musicServiceManager.getPublicPlaylistTracks(playlist)
                print("✅ UserPlaylistsView: Successfully loaded \(songs.count) songs")
                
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
                    print("✅ UserPlaylistsView: Updated UI with \(finalSongs.count) songs")
                }
            } catch {
                print("❌ UserPlaylistsView: Error loading playlist songs: \(error.localizedDescription)")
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
                    
                    print("❌ Failed to load playlist songs for \(playlist.name): \(errorMessage)")
                    print("   Platform: \(playlist.platform), ID: \(playlist.platformId)")
                    print("   Original error: \(error.localizedDescription)")
                    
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
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.gray.opacity(0.1))
                    .frame(width: 80, height: 80)
                
                if let artworkUrl = playlist.artworkUrl, let url = URL(string: artworkUrl) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else {
                            Image(systemName: "music.note.list")
                                .font(.system(size: 24))
                                .foregroundColor(.gray)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 24))
                        .foregroundColor(.gray)
                }
            }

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

struct UserRepliesView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    let searchText: String
    @State private var replies: [Codable] = []
    @State private var reposts: [Repost] = []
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
        
        // Sort by creation date (newest first)
        return items.sorted { item1, item2 in
            let date1: Date
            let date2: Date
            
            if let repost1 = item1 as? Repost {
                date1 = repost1.createdAt
            } else if let comment1 = item1 as? ReviewComment {
                date1 = comment1.createdAt
            } else if let discoveryComment1 = item1 as? DiscoveryComment {
                date1 = discoveryComment1.createdAt
            } else {
                date1 = Date.distantPast
            }
            
            if let repost2 = item2 as? Repost {
                date2 = repost2.createdAt
            } else if let comment2 = item2 as? ReviewComment {
                date2 = comment2.createdAt
            } else if let discoveryComment2 = item2 as? DiscoveryComment {
                date2 = discoveryComment2.createdAt
            } else {
                date2 = Date.distantPast
            }
            
            return date1 > date2
        }
    }
    
    private var filteredItems: [Codable] {
        if searchText.isEmpty {
            return allItems
        } else {
            return allItems.filter { item in
                let content: String
                let authorName: String
                
                if let repost = item as? Repost {
                    switch repost.contentType {
                    case .review:
                        content = repost.content?.review?.lowercased() ?? ""
                        authorName = ""
                    case .discovery:
                        content = repost.discovery?.message?.lowercased() ?? ""
                        authorName = ""
                    case .comment:
                        content = (repost.comment?.content ?? repost.discoveryComment?.content ?? "").lowercased()
                        authorName = ""
                    }
                } else if let reviewComment = item as? ReviewComment {
                    content = reviewComment.content.lowercased()
                    authorName = (reviewComment.author?.display_name ?? reviewComment.author?.username ?? "").lowercased()
                } else if let discoveryComment = item as? DiscoveryComment {
                    content = discoveryComment.content.lowercased()
                    authorName = (discoveryComment.author?.display_name ?? discoveryComment.author?.username ?? "").lowercased()
                } else {
                    return false
                }
                
                let searchLower = searchText.lowercased()
                return content.contains(searchLower) || authorName.contains(searchLower)
            }
        }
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
                .padding(.vertical, 40)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(filteredItems.enumerated()), id: \.offset) { index, item in
                        VStack(spacing: 0) {
                            if let repost = item as? Repost {
                                RepostRowView(repost: repost)
                                    .padding(.horizontal, 16)
                            } else {
                                TwitterCommentRow(
                                    parent: getParentType(for: item),
                                    comment: item,
                                    onReply: {},
                                    onDelete: {
                                        Task { await loadReplies() }
                                    },
                                    navigateToParent: true
                                )
                                .padding(.horizontal, 16)
                            }
                            
                            if index < filteredItems.count - 1 {
                                Divider()
                                    .padding(.horizontal, 32)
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
            if replies.isEmpty && reposts.isEmpty {
                loadReplies()
            }
        }
    }
    
    private func loadReplies() {
        guard !isLoading else { return }
        isLoading = true
        
        Task {
            do {
                guard let userIdString = viewModel.user?.id,
                      let userId = UUID(uuidString: userIdString) else { return }
                
                // Load both comments and reposts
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
                
                let (newReplies, newReposts) = try await (commentsTask, repostsTask)
                
                await MainActor.run {
                    self.replies = newReplies
                    self.reposts = newReposts
                    self.currentPage = 1
                    self.hasMoreData = newReplies.count == pageSize || newReposts.count == pageSize
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                }
                print("Error loading replies: \(error)")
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
                print("Error loading more replies: \(error)")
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
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                // Profile Avatar
                if let authorId = authorId {
                    NavigationLink(destination: ProfileNavigationHelper.profileView(for: authorId)) {
                        ProfileAvatar.small(avatarUrl: author?.avatar_url)
                            .frame(width: 40, height: 40)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(Color(.systemGray5), lineWidth: 1))
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    ProfileAvatar.small(avatarUrl: author?.avatar_url)
                        .frame(width: 40, height: 40)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color(.systemGray5), lineWidth: 1))
                }
                
                // Main content
                VStack(alignment: .leading, spacing: 6) {
                    // Header with name, timestamp, and menu
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            if let author = author, let authorId = authorId {
                                NavigationLink(destination: ProfileNavigationHelper.profileView(for: authorId)) {
                                    Text(author.displayName ?? author.username ?? "Unknown")
                                        .appTextStyle(.secondary)
                                        .foregroundColor(.primary)
                                }
                                .buttonStyle(PlainButtonStyle())
                            } else {
                                Text(author?.displayName ?? author?.username ?? "Unknown")
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.primary)
                            }
                            
                            Text(timeAgoString(from: createdAt))
                                .appTextStyle(.caption)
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



struct UserRecentlyPlayedView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedSongForDetail: Song? = nil
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(.systemBackground).ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Recently Listened")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)
                            
                            Text("Latest music activity")
                                .appTextStyle(.body)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        
                        Button(action: { dismiss() }) {
                            ZStack {
                                Circle()
                                    .fill(Color(.systemGray6))
                                    .frame(width: 36, height: 36)
                                
                                Image(systemName: "xmark")
                                    .appTextStyle(.secondary)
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
