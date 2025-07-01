import SwiftUI

struct UserProfileView: View {
    let userID: UUID
    @StateObject private var viewModel = UserProfileViewModel()
    @EnvironmentObject var authViewModel: AuthViewModel
    
    enum ActiveSheet: Identifiable {
        case followers, following
        case favoriteSongs, favoriteAlbums, favoriteArtists, listeningHistory
        
        var id: Self { self }
    }
    
    // State for showing various sheets
    @State private var activeSheet: ActiveSheet?
    @State private var selectedFavoritesTab: FavoritesTab = .songs
    
    // State variables for favorites (view-only for friends' profiles)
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
                
                if viewModel.isLoading {
                    ProgressView("Loading...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let user = viewModel.user {
                    // Check if the profile is private and we should block content
                    let isPrivate = user.privacy_settings?.is_private_account ?? false
                    let canViewProfile = !isPrivate || viewModel.relationshipStatus == .following || viewModel.relationshipStatus == .isSelf
                    
                    if !canViewProfile {
                        // Show the header, but replace the content with a privacy message
                        VStack {
                            UserProfileHeaderView(
                                user: user,
                                viewModel: viewModel,
                                userID: userID,
                                activeSheet: $activeSheet
                            )
                            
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
                    } else {
                        // Show the full profile content
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                // Profile header - matching ProfileView style
                                UserProfileHeaderView(
                                    user: user,
                                    viewModel: viewModel,
                                    userID: userID,
                                    activeSheet: $activeSheet
                                )
                                
                                // Favorites section - matching ProfileView style
                                UserFavoritesView(
                                    viewModel: viewModel,
                                    selectedFavoritesTab: $selectedFavoritesTab,
                                    selectedSong: $selectedSong,
                                    selectedAlbum: $selectedAlbum,
                                    selectedArtist: $selectedArtist,
                                    refreshTrigger: $refreshTrigger,
                                    showSongReviews: $showSongReviews,
                                    showAlbumReviews: $showAlbumReviews,
                                    showArtistReviews: $showArtistReviews,
                                    startingSong: $startingSong,
                                    startingAlbum: $startingAlbum,
                                    startingArtist: $startingArtist
                                )
                                .padding(.top, 16)
                                .padding(.bottom, 32)
                            }
                        }
                        .refreshable {
                            Task {
                                guard let currentUserIDString = authViewModel.user?.id else { return }
                                await viewModel.loadData(for: userID, currentUserID: currentUserIDString)
                            }
                        }
                        .padding(.vertical)
                    }
                } else if let error = viewModel.error {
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
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(item: $activeSheet) { sheet in
            UserProfileSheetManager(
                sheet: sheet,
                viewModel: viewModel
            )
            .environmentObject(authViewModel)
        }
        // Present review feeds for viewing friends' reviews (read-only)
        .fullScreenCover(isPresented: $showSongReviews) {
            FriendSongReviewsFeedView(viewModel: viewModel, startingSong: startingSong)
        }
        .fullScreenCover(isPresented: $showAlbumReviews) {
            FriendAlbumReviewsFeedView(viewModel: viewModel, startingAlbum: startingAlbum)
        }
        .fullScreenCover(isPresented: $showArtistReviews) {
            FriendArtistReviewsFeedView(viewModel: viewModel, startingArtist: startingArtist)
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
                print("[UserProfileView] Warning: authViewModel.user?.id is still nil after attempts")
                return 
            }
            
            await viewModel.loadData(for: userID, currentUserID: currentUserIDString)
        }
    }
    

}

// MARK: - User Profile Header (matching ProfileHeaderView but view-only)
struct UserProfileHeaderView: View {
    let user: Profile
    @ObservedObject var viewModel: UserProfileViewModel
    let userID: UUID
    @Binding var activeSheet: UserProfileView.ActiveSheet?
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        VStack(spacing: 0) {
            // Main profile section - Instagram style (matching ProfileHeaderView)
            VStack(spacing: 16) {
                // Top row: Profile pic + stats
                HStack(alignment: .center, spacing: 0) {
                    // Left side: Profile image and name
                    VStack(spacing: 8) {
                        ProfileAvatar.large(avatarUrl: user.avatarURL)
                        
                        Text(user.displayName ?? user.username ?? "Unknown")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundColor(.black)
                            .multilineTextAlignment(.center)
                    }
                    .frame(width: 100)
                    
                    Spacer()
                    
                    // Right side: Stats (Instagram style horizontal layout)
                    HStack(spacing: 32) {
                        VStack(spacing: 4) {
                            Text("\(viewModel.following.count)")
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundColor(.black)
                            
                            Button(action: { activeSheet = .following }) {
                                Text("following")
                                    .font(.system(size: 14, weight: .regular, design: .rounded))
                                    .foregroundColor(.gray)
                            }
                        }
                        
                        VStack(spacing: 4) {
                            Text("\(viewModel.followers.count)")
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundColor(.black)
                            
                            Button(action: { activeSheet = .followers }) {
                                Text("followers")
                                    .font(.system(size: 14, weight: .regular, design: .rounded))
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                    .padding(.trailing, 8)
                }
                .padding(.horizontal, 20)
                
                // Action buttons row (Instagram style) - follow/unfollow + stats buttons
                HStack(spacing: 12) {
                    if viewModel.relationshipStatus != .isSelf {
                        relationshipButton
                            .frame(maxWidth: .infinity)
                    } else {
                        // Provide an alternative view or empty space if it's the user's own profile
                        // to maintain layout consistency.
                        editProfileButton
                            .frame(maxWidth: .infinity)
                    }
                    
                    // Stats button is now conditional based on privacy settings
                    statsButton
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 20)
            }
            .padding(.top, 12)
            .padding(.bottom, 16)
            
            // Bio and links section
            bioAndLinksSection
        }
    }
    
    @ViewBuilder
    private var relationshipButton: some View {
        let status = viewModel.relationshipStatus
        
        if status == .notFollowing, !(viewModel.user?.privacy_settings?.allow_follow_requests ?? true) {
            // User does not allow follow requests
            Text("Not Accepting Requests")
                .font(.system(size: 14, weight: .semibold))
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Color(.systemGray5))
                .foregroundColor(.gray)
                .cornerRadius(8)
        } else {
            // Regular follow/unfollow/pending button
            Button(action: {
                handleRelationshipAction(for: status)
            }) {
                Text(relationshipButtonText(for: status))
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(relationshipButtonBackgroundColor(for: status))
                    .foregroundColor(relationshipButtonForegroundColor(for: status))
                    .cornerRadius(8)
            }
        }
    }
    
    private var editProfileButton: some View {
        // Placeholder for an "Edit Profile" button on self-view
        Button(action: {
            // Action to navigate to edit profile view
        }) {
            Text("Edit Profile")
                .font(.system(size: 14, weight: .semibold))
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Color(.systemGray5))
                .foregroundColor(.black)
                .cornerRadius(8)
        }
    }
    
    @ViewBuilder
    private var statsButton: some View {
        if let privacy = viewModel.user?.privacy_settings,
           (privacy.share_listening_stats ?? true) && (privacy.show_listening_activity ?? true) {
            Button(action: { activeSheet = .listeningHistory }) {
                HStack(spacing: 6) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 14, weight: .medium))
                    Text("Stats")
                        .font(.system(size: 14, weight: .semibold))
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Color(.systemGray5))
                .foregroundColor(.black)
                .cornerRadius(8)
            }
        } else {
            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 14, weight: .medium))
                Text("Stats Private")
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(Color(.systemGray6))
            .foregroundColor(.gray)
            .cornerRadius(8)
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
        case .following, .pending: return Color(.systemGray5)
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
    
    private var bioAndLinksSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let bio = user.bio, !bio.isEmpty {
                Text(bio)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            
            if let links = user.website_links, !links.isEmpty, let url = URL(string: links[0]) {
                Link(destination: url) {
                    Text(links[0])
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.blue)
                }
            }
        }
        .padding(.horizontal, 20)
    }
}

// MARK: - User Favorites View (matching FavoritesView but view-only)
struct UserFavoritesView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var selectedFavoritesTab: UserProfileView.FavoritesTab
    @Binding var selectedSong: Song?
    @Binding var selectedAlbum: Album?
    @Binding var selectedArtist: String?
    @Binding var refreshTrigger: Bool
    @Binding var showSongReviews: Bool
    @Binding var showAlbumReviews: Bool
    @Binding var showArtistReviews: Bool
    @Binding var startingSong: Song?
    @Binding var startingAlbum: Album?
    @Binding var startingArtist: String?

    var body: some View {
        VStack(spacing: 0) {
            // Clean header (no search/add functionality)
            HStack {
                Text("Favorites")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            
            // Instagram-style tab bar (matching FavoritesView)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(UserProfileView.FavoritesTab.allCases, id: \.self) { tab in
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
                    UserFavoriteSongsSection(
                        viewModel: viewModel,
                        selectedSong: $selectedSong,
                        refreshTrigger: $refreshTrigger,
                        showSongReviews: $showSongReviews,
                        startingSong: $startingSong
                    )
                case .albums:
                    UserFavoriteAlbumsSection(
                        viewModel: viewModel,
                        selectedAlbum: $selectedAlbum,
                        refreshTrigger: $refreshTrigger,
                        showAlbumReviews: $showAlbumReviews,
                        startingAlbum: $startingAlbum
                    )
                case .artists:
                    UserFavoriteArtistsSection(
                        viewModel: viewModel,
                        selectedArtist: $selectedArtist,
                        refreshTrigger: $refreshTrigger,
                        showArtistReviews: $showArtistReviews,
                        startingArtist: $startingArtist
                    )
                }
            }
        }
    }
}

// MARK: - User Favorite Songs Section (view-only, matching grid layout)
struct UserFavoriteSongsSection: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var selectedSong: Song?
    @Binding var refreshTrigger: Bool
    @Binding var showSongReviews: Bool
    @Binding var startingSong: Song?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Favorites grid (matching ProfileView's compact grid)
            if viewModel.favoriteSongs.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "music.note")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No favorite songs yet")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    Text("This user hasn't favorited any songs yet")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 3), spacing: 1) {
                    ForEach(viewModel.favoriteSongs, id: \.id) { favorite in
                        ViewOnlyCompactFavoriteSongCard(
                            favorite: favorite,
                            onTap: { 
                                // Convert UserFavorite to Song for review viewing
                                if let song = favorite.toSong() {
                                    startingSong = song
                                    showSongReviews = true
                                }
                            }
                        )
                    }
                }
            }
        }
    }
}

// MARK: - User Favorite Albums Section (view-only, matching grid layout)
struct UserFavoriteAlbumsSection: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var selectedAlbum: Album?
    @Binding var refreshTrigger: Bool
    @Binding var showAlbumReviews: Bool
    @Binding var startingAlbum: Album?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Favorites grid (matching ProfileView's compact grid)
            if viewModel.favoriteAlbums.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "square.stack")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No favorite albums yet")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    Text("This user hasn't favorited any albums yet")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 3), spacing: 1) {
                    ForEach(viewModel.favoriteAlbums, id: \.id) { favorite in
                        ViewOnlyCompactFavoriteAlbumCard(
                            favorite: favorite,
                            onTap: { 
                                // Convert UserFavorite to Album for review viewing
                                if let album = favorite.toAlbum() {
                                    startingAlbum = album
                                    showAlbumReviews = true
                                }
                            }
                        )
                    }
                }
            }
        }
    }
}

// MARK: - User Favorite Artists Section (view-only, matching grid layout)
struct UserFavoriteArtistsSection: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var selectedArtist: String?
    @Binding var refreshTrigger: Bool
    @Binding var showArtistReviews: Bool
    @Binding var startingArtist: String?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Favorites grid (matching ProfileView's compact grid)
            if viewModel.favoriteArtists.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No favorite artists yet")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    Text("This user hasn't favorited any artists yet")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 3), spacing: 1) {
                    ForEach(viewModel.favoriteArtists, id: \.id) { favorite in
                        ViewOnlyCompactFavoriteArtistCard(
                            favorite: favorite,
                            onTap: { 
                                // Set artist name for review viewing
                                if let artistName = favorite.title {
                                    startingArtist = artistName
                                    showArtistReviews = true
                                }
                            }
                        )
                    }
                }
            }
        }
    }
}

// MARK: - View-Only Card Components (matching ProfileView's compact style)

struct ViewOnlyCompactFavoriteSongCard: View {
    let favorite: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            ZStack {
                // Album art or placeholder - Instagram style square image
                if let metadata = favorite.itemMetadata,
                   let data = metadata.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let artUrl = json["albumArtUrl"] as? String,
                   !artUrl.isEmpty {
                    CachedAsyncImage(urlString: artUrl) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Rectangle()
                            .fill(Color.gray.opacity(0.1))
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 20))
                                    .foregroundColor(.gray)
                            )
                    }
                } else {
                    Rectangle()
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 20))
                                .foregroundColor(.gray)
                        )
                }
                
                // Gradient overlay for text readability
                LinearGradient(
                    gradient: Gradient(colors: [Color.clear, Color.black.opacity(0.3)]),
                    startPoint: .center,
                    endPoint: .bottom
                )
                
                // Rating indicator in top right (view-only)
                if let rating = favorite.rating, rating > 0 {
                    VStack {
                        HStack {
                            Spacer()
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 8))
                                    .foregroundColor(.yellow)
                                Text("\(rating)")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.black.opacity(0.7)))
                        }
                        Spacer()
                    }
                    .padding(8)
                }
                
                // Song info overlay at bottom - minimal text
                VStack {
                    Spacer()
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(favorite.title ?? "Unknown")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                            
                            if let metadata = favorite.itemMetadata,
                               let data = metadata.data(using: .utf8),
                               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                               let artist = json["artist"] as? String {
                                Text(artist)
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundColor(.white.opacity(0.9))
                                    .lineLimit(1)
                                    .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                            }
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit) // Perfect square like Instagram
        .clipShape(RoundedRectangle(cornerRadius: 2)) // Minimal corner radius like Instagram
        .buttonStyle(PlainButtonStyle())
    }
}

struct ViewOnlyCompactFavoriteAlbumCard: View {
    let favorite: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            ZStack {
                // Album art or placeholder - Instagram style square image
                if let metadata = favorite.itemMetadata,
                   let data = metadata.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let artUrl = json["albumArtUrl"] as? String,
                   !artUrl.isEmpty {
                    CachedAsyncImage(urlString: artUrl) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Rectangle()
                            .fill(Color.gray.opacity(0.1))
                            .overlay(
                                Image(systemName: "opticaldisc")
                                    .font(.system(size: 20))
                                    .foregroundColor(.gray)
                            )
                    }
                } else {
                    Rectangle()
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: "opticaldisc")
                                .font(.system(size: 20))
                                .foregroundColor(.gray)
                        )
                }
                
                // Gradient overlay for text readability
                LinearGradient(
                    gradient: Gradient(colors: [Color.clear, Color.black.opacity(0.3)]),
                    startPoint: .center,
                    endPoint: .bottom
                )
                
                // Rating indicator in top right (view-only)
                if let rating = favorite.rating, rating > 0 {
                    VStack {
                        HStack {
                            Spacer()
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 8))
                                    .foregroundColor(.yellow)
                                Text("\(rating)")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.black.opacity(0.7)))
                        }
                        Spacer()
                    }
                    .padding(8)
                }
                
                // Album info overlay at bottom - minimal text
                VStack {
                    Spacer()
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(favorite.title ?? "Unknown")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                            
                            if let metadata = favorite.itemMetadata,
                               let data = metadata.data(using: .utf8),
                               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                               let artist = json["artist"] as? String {
                                Text(artist)
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundColor(.white.opacity(0.9))
                                    .lineLimit(1)
                                    .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                            }
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit) // Perfect square like Instagram
        .clipShape(RoundedRectangle(cornerRadius: 2)) // Minimal corner radius like Instagram
        .buttonStyle(PlainButtonStyle())
    }
}

struct ViewOnlyCompactFavoriteArtistCard: View {
    let favorite: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            ZStack {
                // Artist placeholder - Instagram style square
                Rectangle()
                    .fill(Color.gray.opacity(0.1))
                    .overlay(
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.gray)
                    )
                
                // Gradient overlay for text readability
                LinearGradient(
                    gradient: Gradient(colors: [Color.clear, Color.black.opacity(0.3)]),
                    startPoint: .center,
                    endPoint: .bottom
                )
                
                // Rating indicator in top right (view-only)
                if let rating = favorite.rating, rating > 0 {
                    VStack {
                        HStack {
                            Spacer()
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 8))
                                    .foregroundColor(.yellow)
                                Text("\(rating)")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.black.opacity(0.7)))
                        }
                        Spacer()
                    }
                    .padding(8)
                }
                
                // Artist name overlay at bottom - minimal text
                VStack {
                    Spacer()
                    HStack {
                        Text(favorite.title ?? "Unknown Artist")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit) // Perfect square like Instagram
        .clipShape(RoundedRectangle(cornerRadius: 2)) // Minimal corner radius like Instagram
        .buttonStyle(PlainButtonStyle())
    }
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
            FriendListeningHistoryView(viewModel: viewModel)
        case .favoriteSongs, .favoriteAlbums, .favoriteArtists:
            // Favorites are view-only for friends' profiles
            EmptyView()
        }
    }
}

// MARK: - Friend Review Feed Views (Read-Only)

struct FriendSongReviewsFeedView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    let startingSong: Song?
    @State private var scrollPosition: Int = 0
    @Environment(\.dismiss) private var dismiss
    @State private var hasScrolledToTarget = false
    
    private var songs: [Song] {
        return viewModel.favoriteSongs.compactMap { $0.toSong() }
    }
    
    private var startingIndex: Int {
        guard let startingSong = startingSong,
              let index = songs.firstIndex(where: { $0.id == startingSong.id }) else {
            return 0
        }
        return index
    }
    
    var body: some View {
        NavigationView {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                            FriendSongReviewCard(
                                song: song,
                                favorite: viewModel.favoriteSongs.first { $0.toSong()?.id == song.id },
                                index: index,
                                totalCount: songs.count
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: UIScreen.main.bounds.height - 100)
                            .id(index)
                            .onAppear {
                                scrollPosition = index
                            }
                        }
                        
                        Color.clear.frame(height: 100)
                    }
                }
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        if let targetIndex = songs.firstIndex(where: { $0.id == startingSong?.id }) {
                            proxy.scrollTo(targetIndex, anchor: UnitPoint.top)
                            scrollPosition = targetIndex
                            hasScrolledToTarget = true
                        }
                    }
                }
                .ignoresSafeArea(.all, edges: .bottom)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") {
                        dismiss()
                    }
                    .foregroundColor(.black)
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(.white, for: .navigationBar)
        }
        .preferredColorScheme(.light)
    }
}

struct FriendAlbumReviewsFeedView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    let startingAlbum: Album?
    @Environment(\.dismiss) private var dismiss
    
    private var albums: [Album] {
        return viewModel.favoriteAlbums.compactMap { $0.toAlbum() }
    }
    
    var body: some View {
        NavigationView {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(albums.enumerated()), id: \.element.id) { index, album in
                        FriendAlbumReviewCard(
                            album: album,
                            favorite: viewModel.favoriteAlbums.first { $0.toAlbum()?.id == album.id },
                            index: index,
                            totalCount: albums.count
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: UIScreen.main.bounds.height - 100)
                    }
                    
                    Color.clear.frame(height: 100)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") {
                        dismiss()
                    }
                    .foregroundColor(.black)
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(.white, for: .navigationBar)
        }
        .preferredColorScheme(.light)
    }
}

struct FriendArtistReviewsFeedView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    let startingArtist: String?
    @Environment(\.dismiss) private var dismiss
    
    private var artists: [String] {
        return viewModel.favoriteArtists.compactMap { $0.title }
    }
    
    var body: some View {
        NavigationView {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(artists.enumerated()), id: \.element) { index, artist in
                        FriendArtistReviewCard(
                            artistName: artist,
                            favorite: viewModel.favoriteArtists.first { $0.title == artist },
                            index: index,
                            totalCount: artists.count
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: UIScreen.main.bounds.height - 100)
                    }
                    
                    Color.clear.frame(height: 100)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") {
                        dismiss()
                    }
                    .foregroundColor(.black)
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(.white, for: .navigationBar)
        }
        .preferredColorScheme(.light)
    }
}

// MARK: - Friend Review Cards (Read-Only)

struct FriendSongReviewCard: View {
    let song: Song
    let favorite: UserFavorite?
    let index: Int
    let totalCount: Int
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.white
                
                VStack(spacing: 24) {
                    Spacer()
                    
                    // Album artwork
                    CachedAsyncImage(urlString: song.albumArtUrl) { image in
                        image.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color.gray.opacity(0.1))
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 60))
                                    .foregroundColor(.gray)
                            )
                    }
                    .frame(width: 280, height: 280)
                    .cornerRadius(16)
                    .shadow(color: .black.opacity(0.1), radius: 10)
                    
                    // Song info
                    VStack(spacing: 8) {
                        Text(song.title)
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.black)
                            .multilineTextAlignment(.center)
                        Text(song.artist)
                            .font(.headline)
                            .foregroundColor(.gray)
                        Text(song.album)
                            .font(.subheadline)
                            .foregroundColor(.gray.opacity(0.8))
                    }
                    
                    // Rating (read-only)
                    VStack(spacing: 8) {
                        Text("Rating")
                            .font(.headline)
                            .foregroundColor(.black)
                        
                        HStack(spacing: 8) {
                            ForEach(1...5, id: \.self) { index in
                                Image(systemName: index <= (favorite?.rating ?? 0) ? "star.fill" : "star")
                                    .font(.system(size: 24))
                                    .foregroundColor(index <= (favorite?.rating ?? 0) ? .yellow : .gray)
                            }
                        }
                    }
                    
                    // Review (read-only)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Review")
                            .font(.headline)
                            .foregroundColor(.black)
                        
                        if let review = favorite?.review, !review.isEmpty {
                            Text(review)
                                .font(.body)
                                .foregroundColor(.black)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            Text("No review written")
                                .font(.body)
                                .foregroundColor(.gray.opacity(0.7))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    
                    Spacer()
                }
                .padding(.horizontal, 24)
            }
        }
    }
}

struct FriendAlbumReviewCard: View {
    let album: Album
    let favorite: UserFavorite?
    let index: Int
    let totalCount: Int
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.white
                
                VStack(spacing: 24) {
                    Spacer()
                    
                    // Album artwork
                    CachedAsyncImage(urlString: album.artworkUrl) { image in
                        image.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color.gray.opacity(0.1))
                            .overlay(
                                Image(systemName: "opticaldisc")
                                    .font(.system(size: 60))
                                    .foregroundColor(.gray)
                            )
                    }
                    .frame(width: 280, height: 280)
                    .cornerRadius(16)
                    .shadow(color: .black.opacity(0.1), radius: 10)
                    
                    // Album info
                    VStack(spacing: 8) {
                        Text(album.title)
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.black)
                            .multilineTextAlignment(.center)
                        Text(album.artist)
                            .font(.headline)
                            .foregroundColor(.gray)
                    }
                    
                    // Rating (read-only)
                    VStack(spacing: 8) {
                        Text("Rating")
                            .font(.headline)
                            .foregroundColor(.black)
                        
                        HStack(spacing: 8) {
                            ForEach(1...5, id: \.self) { index in
                                Image(systemName: index <= (favorite?.rating ?? 0) ? "star.fill" : "star")
                                    .font(.system(size: 24))
                                    .foregroundColor(index <= (favorite?.rating ?? 0) ? .yellow : .gray)
                            }
                        }
                    }
                    
                    // Review (read-only)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Review")
                            .font(.headline)
                            .foregroundColor(.black)
                        
                        if let review = favorite?.review, !review.isEmpty {
                            Text(review)
                                .font(.body)
                                .foregroundColor(.black)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            Text("No review written")
                                .font(.body)
                                .foregroundColor(.gray.opacity(0.7))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    
                    Spacer()
                }
                .padding(.horizontal, 24)
            }
        }
    }
}

struct FriendArtistReviewCard: View {
    let artistName: String
    let favorite: UserFavorite?
    let index: Int
    let totalCount: Int
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.white
                
                VStack(spacing: 24) {
                    Spacer()
                    
                    // Artist placeholder
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: "person.2.fill")
                                .font(.system(size: 60))
                                .foregroundColor(.gray)
                        )
                        .frame(width: 280, height: 280)
                        .shadow(color: .black.opacity(0.1), radius: 10)
                    
                    // Artist info
                    VStack(spacing: 8) {
                        Text(artistName)
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.black)
                            .multilineTextAlignment(.center)
                    }
                    
                    // Rating (read-only)
                    VStack(spacing: 8) {
                        Text("Rating")
                            .font(.headline)
                            .foregroundColor(.black)
                        
                        HStack(spacing: 8) {
                            ForEach(1...5, id: \.self) { index in
                                Image(systemName: index <= (favorite?.rating ?? 0) ? "star.fill" : "star")
                                    .font(.system(size: 24))
                                    .foregroundColor(index <= (favorite?.rating ?? 0) ? .yellow : .gray)
                            }
                        }
                    }
                    
                    // Review (read-only)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Review")
                            .font(.headline)
                            .foregroundColor(.black)
                        
                        if let review = favorite?.review, !review.isEmpty {
                            Text(review)
                                .font(.body)
                                .foregroundColor(.black)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            Text("No review written")
                                .font(.body)
                                .foregroundColor(.gray.opacity(0.7))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    
                    Spacer()
                }
                .padding(.horizontal, 24)
            }
        }
    }
}

// MARK: - Friend Listening History View (Read-Only)

struct FriendListeningHistoryView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: UserProfileViewModel
    @State private var isLoading = false
    @State private var errorMessage: String? = nil
    
    init(viewModel: UserProfileViewModel) {
        self.viewModel = viewModel
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Modern Header with Stats
                VStack(spacing: 20) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(viewModel.user?.display_name ?? viewModel.user?.username ?? "Friend")'s Music")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundColor(.primary)
                            Text(getStatsText())
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        
                        Button(action: { dismiss() }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.primary)
                                .frame(width: 32, height: 32)
                                .background(Color(.systemGray6))
                                .cornerRadius(16)
                        }
                    }
                    
                    VStack(spacing: 16) {
                        // Time period selector
                        HStack(spacing: 8) {
                            ForEach(TimePeriod.allCases, id: \.self) { period in
                                Button(action: {
                                    viewModel.selectedTimePeriod = period
                                    viewModel.updateDisplayItems()
                                }) {
                                    Text(period.rawValue)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(viewModel.selectedTimePeriod == period ? .white : .primary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 16)
                                                .fill(viewModel.selectedTimePeriod == period ? Color.black : Color(.systemGray6))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16)
                                                .stroke(Color(.systemGray4), lineWidth: viewModel.selectedTimePeriod == period ? 0 : 0.5)
                                        )
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                            Spacer()
                        }
                        
                        // Content type selector
                        HStack(spacing: 8) {
                            ForEach(ContentType.allCases, id: \.self) { type in
                                Button(action: {
                                    viewModel.selectedContentType = type
                                    viewModel.updateDisplayItems()
                                }) {
                                    HStack(spacing: 6) {
                                        Image(systemName: getContentTypeIcon(type))
                                            .font(.system(size: 12, weight: .medium))
                                        Text(type.rawValue)
                                            .font(.system(size: 14, weight: .medium))
                                    }
                                    .foregroundColor(viewModel.selectedContentType == type ? .white : .primary)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 20)
                                            .fill(viewModel.selectedContentType == type ? Color.black : Color(.systemGray6))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 20)
                                            .stroke(Color(.systemGray4), lineWidth: viewModel.selectedContentType == type ? 0 : 0.5)
                                    )
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                            Spacer()
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
                .background(
                    LinearGradient(
                        gradient: Gradient(colors: [Color.white, Color(.systemGray6).opacity(0.3)]),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    Rectangle()
                        .frame(height: 1)
                        .foregroundColor(Color(.systemGray5)),
                    alignment: .bottom
                )
                
                // Content
                if isLoading {
                    VStack(spacing: 24) {
                        ZStack {
                            Circle()
                                .stroke(Color(.systemGray5), lineWidth: 3)
                                .frame(width: 60, height: 60)
                            
                            ProgressView()
                                .scaleEffect(1.5)
                                .progressViewStyle(CircularProgressViewStyle(tint: .black))
                        }
                        
                        VStack(spacing: 8) {
                            Text("Loading music history")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.primary)
                            Text("Analyzing listening patterns...")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemGray6).opacity(0.3))
                } else if let errorMessage = errorMessage {
                    VStack(spacing: 24) {
                        ZStack {
                            Circle()
                                .fill(Color.red.opacity(0.1))
                                .frame(width: 80, height: 80)
                            
                            Image(systemName: "exclamationmark.triangle")
                                .font(.system(size: 32, weight: .light))
                                .foregroundColor(.red)
                        }
                        
                        VStack(spacing: 8) {
                            Text("Unable to load music history")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.primary)
                            Text(errorMessage)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 32)
                        }
                        
                        Button("Try Again") {
                            Task {
                                await loadListeningHistory()
                            }
                        }
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color.black, Color(.systemGray)]),
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        )
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemGray6).opacity(0.3))
                    .padding()
                } else if getDisplayItemsCount() == 0 {
                    VStack(spacing: 28) {
                        ZStack {
                            Circle()
                                .fill(Color(.systemGray6))
                                .frame(width: 80, height: 80)
                            
                            Image(systemName: getEmptyStateIcon())
                                .font(.system(size: 32, weight: .light))
                                .foregroundColor(.secondary)
                        }
                        
                        VStack(spacing: 12) {
                            Text("No \(viewModel.selectedContentType.rawValue.lowercased()) found")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(.primary)
                            Text("This friend's music activity will appear here once they connect their music platforms and start listening")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 32)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemGray6).opacity(0.3))
                    .padding()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            switch viewModel.selectedContentType {
                            case .songs:
                                ForEach(viewModel.songDisplayItems, id: \.id) { item in
                                    createModernSongCard(item)
                                        .padding(.horizontal, 20)
                                }
                            case .albums:
                                ForEach(viewModel.albumDisplayItems, id: \.id) { item in
                                    createModernAlbumCard(item)
                                        .padding(.horizontal, 20)
                                }
                            case .artists:
                                ForEach(viewModel.artistDisplayItems, id: \.id) { item in
                                    createModernArtistCard(item)
                                        .padding(.horizontal, 20)
                                }
                            }
                        }
                        .padding(.vertical, 16)
                    }
                    .background(Color(.systemGray6).opacity(0.3))
                    .refreshable {
                        await loadListeningHistory()
                    }
                }
            }
            .navigationBarHidden(true)
        }
        .onAppear {
            Task {
                await loadListeningHistory()
            }
        }
    }
    
    private func getContentTypeIcon(_ type: ContentType) -> String {
        switch type {
        case .songs:
            return "music.note"
        case .albums:
            return "opticaldisc"
        case .artists:
            return "person.circle"
        }
    }
    
    // [The rest of the card creation methods would be the same as ModernListeningHistoryView]
    // ... (I'll add the abbreviated versions to keep this concise)
    
    @ViewBuilder
    private func createModernSongCard(_ item: SongDisplayItem) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                // Modern Album Art (same as ModernListeningHistoryView)
                Group {
                    if let url = URL(string: item.song.albumArtUrl), !item.song.albumArtUrl.isEmpty {
                        CachedAsyncImage(urlString: item.song.albumArtUrl) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay(
                                    Image(systemName: "music.note")
                                        .font(.system(size: 20, weight: .light))
                                        .foregroundColor(.secondary)
                                )
                        }
                    } else {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(
                                LinearGradient(
                                    gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 20, weight: .light))
                                    .foregroundColor(.secondary)
                            )
                    }
                }
                .frame(width: 64, height: 64)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
                
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.song.title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(item.song.artist)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                            Text(formatDate(item.lastPlayed))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        
                        if !item.sources.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "music.note")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary)
                                Text(getSourcesDisplayText(item.sources))
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Spacer()
                        
                        // Modern play count badge
                        HStack(spacing: 4) {
                            Text("\(item.playCount)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                            Image(systemName: "play.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color.black, Color(.systemGray)]),
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        )
                    }
                }
                
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
        )
    }
    
    // Similar methods for albums and artists...
    @ViewBuilder
    private func createModernAlbumCard(_ item: AlbumDisplayItem) -> some View {
        // Similar implementation as ModernListeningHistoryView
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Group {
                    if let url = URL(string: item.albumArtUrl), !item.albumArtUrl.isEmpty {
                        CachedAsyncImage(urlString: item.albumArtUrl) { image in
                            image.resizable().aspectRatio(contentMode: .fill)
                        } placeholder: {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(LinearGradient(gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]), startPoint: .topLeading, endPoint: .bottomTrailing))
                                .overlay(Image(systemName: "opticaldisc").font(.system(size: 20, weight: .light)).foregroundColor(.secondary))
                        }
                    } else {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(LinearGradient(gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]), startPoint: .topLeading, endPoint: .bottomTrailing))
                            .overlay(Image(systemName: "opticaldisc").font(.system(size: 20, weight: .light)).foregroundColor(.secondary))
                    }
                }
                .frame(width: 64, height: 64)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
                
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.albumName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(item.artistName)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                            Text(formatDate(item.lastPlayed))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                        
                        HStack(spacing: 4) {
                            Text("\(item.playCount)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                            Image(systemName: "opticaldisc")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(LinearGradient(gradient: Gradient(colors: [Color.black, Color(.systemGray)]), startPoint: .leading, endPoint: .trailing)))
                    }
                }
                
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white).shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2))
    }
    
    @ViewBuilder
    private func createModernArtistCard(_ item: ArtistDisplayItem) -> some View {
        // Similar implementation as ModernListeningHistoryView
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Circle()
                    .fill(LinearGradient(gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]), startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 60, height: 60)
                    .overlay(Image(systemName: "person.fill").font(.system(size: 24, weight: .light)).foregroundColor(.secondary))
                
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.artistName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text("Top song: \(item.topSong)")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                            Text(formatDate(item.lastPlayed))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                        
                        HStack(spacing: 4) {
                            Text("\(item.playCount)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                            Image(systemName: "person.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(LinearGradient(gradient: Gradient(colors: [Color.black, Color(.systemGray)]), startPoint: .leading, endPoint: .trailing)))
                    }
                }
                
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white).shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2))
    }
    
    private func loadListeningHistory() async {
        guard let userID = viewModel.user?.id,
              let uuid = UUID(uuidString: userID) else {
            errorMessage = "Invalid user ID"
            return
        }
        
        isLoading = true
        errorMessage = nil
        
        await viewModel.fetchListeningHistory(for: uuid)
        
        if let error = viewModel.error {
            errorMessage = error
        }
        
        isLoading = false
    }
    
    private func formatDate(_ date: Date) -> String {
        let displayFormatter = DateFormatter()
        let now = Date()
        let timeInterval = now.timeIntervalSince(date)
        
        if timeInterval < 60 {
            return "Just now"
        } else if timeInterval < 3600 {
            let minutes = Int(timeInterval / 60)
            return "\(minutes)m ago"
        } else if timeInterval < 86400 {
            let hours = Int(timeInterval / 3600)
            return "\(hours)h ago"
        } else if timeInterval < 604800 {
            let days = Int(timeInterval / 86400)
            return "\(days)d ago"
        } else {
            displayFormatter.dateStyle = .short
            displayFormatter.timeStyle = .none
            return displayFormatter.string(from: date)
        }
    }
    
    private func getSourceDisplayName(_ source: String) -> String? {
        switch source.lowercased() {
        case "apple_music":
            return "AM"
        case "spotify":
            return "SP"
        default:
            return nil
        }
    }
    
    private func getSourcesDisplayText(_ sources: Set<String>) -> String {
        let sourceEmojis = sources.compactMap { getSourceDisplayName($0) }
        return sourceEmojis.joined(separator: " ")
    }
    
    private func getStatsText() -> String {
        let filteredCount = getDisplayItemsCount()
        let timePeriodText = viewModel.selectedTimePeriod.rawValue.lowercased()
        let contentTypeText = viewModel.selectedContentType.rawValue.lowercased()
        
        return "\(filteredCount) \(contentTypeText) • \(timePeriodText)"
    }
    
    private func getDisplayItemsCount() -> Int {
        switch viewModel.selectedContentType {
        case .songs:
            return viewModel.songDisplayItems.count
        case .albums:
            return viewModel.albumDisplayItems.count
        case .artists:
            return viewModel.artistDisplayItems.count
        }
    }
    
    private func getEmptyStateIcon() -> String {
        switch viewModel.selectedContentType {
        case .songs:
            return "music.note.list"
        case .albums:
            return "opticaldisc"
        case .artists:
            return "person.2"
        }
    }
}

#Preview {
    UserProfileView(userID: UUID())
        .environmentObject(AuthViewModel())
} 
