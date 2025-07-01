import SwiftUI

struct UserProfileView: View {
    let userID: UUID
    @StateObject private var viewModel = UserProfileViewModel()
    @EnvironmentObject var authViewModel: AuthViewModel
    
    enum ActiveSheet: Identifiable {
        case followers, following
        case favoriteSongs, favoriteAlbums, favoriteArtists
        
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
                            guard let currentUserID = authViewModel.user?.id else { return }
                            await viewModel.loadData(for: userID, currentUserID: currentUserID)
                        }
                    }
                    .padding(.vertical)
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
                                guard let currentUserID = authViewModel.user?.id else { return }
                                await viewModel.loadData(for: userID, currentUserID: currentUserID)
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
            print("[UserProfileView] Task started for userID: \(userID)")
            print("[UserProfileView] AuthViewModel.user: \(authViewModel.user?.id ?? "nil")")
            
            // If authViewModel.user is nil but we're authenticated, try refreshing user data
            if authViewModel.user?.id == nil && authViewModel.isAuthenticated {
                print("[UserProfileView] User is nil but authenticated - refreshing user data")
                await authViewModel.refreshUser()
                print("[UserProfileView] After refresh - AuthViewModel.user: \(authViewModel.user?.id ?? "still nil")")
            }
            
            guard let currentUserID = authViewModel.user?.id else { 
                print("[UserProfileView] ERROR: authViewModel.user?.id is nil - cannot load data")
                return 
            }
            
            print("[UserProfileView] Loading data for userID: \(userID), currentUserID: \(currentUserID)")
            await viewModel.loadData(for: userID, currentUserID: currentUserID)
            print("[UserProfileView] Data loading completed. User: \(viewModel.user?.username ?? "nil")")
        }
        .onAppear {
            print("[UserProfileView] onAppear - AuthViewModel state: isAuthenticated=\(authViewModel.isAuthenticated), authState=\(authViewModel.authState)")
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
                
                // Action buttons row (Instagram style) - only follow/unfollow button
                HStack(spacing: 12) {
                    if viewModel.relationshipStatus != .isSelf {
                        relationshipButton
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.top, 12)
            .padding(.bottom, 16)
            
            // Bio and links section (full width like Instagram)
            bioAndLinksSection
        }
    }
    
    @ViewBuilder
    private var relationshipButton: some View {
        switch viewModel.relationshipStatus {
        case .following:
            Button("Following") {
                Task {
                    await viewModel.unfollowUser(targetUserID: userID)
                }
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.white)
            .frame(height: 32)
            .frame(maxWidth: .infinity)
            .background(Color.gray)
            .cornerRadius(8)
        case .notFollowing:
            Button("Follow") {
                Task {
                    await viewModel.followUser(targetUserID: userID)
                }
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.white)
            .frame(height: 32)
            .frame(maxWidth: .infinity)
            .background(Color.blue)
            .cornerRadius(8)
        case .isSelf:
            EmptyView()
        case .pending:
            Button("Pending") { }
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.gray)
                .frame(height: 32)
                .frame(maxWidth: .infinity)
                .background(Color.gray.opacity(0.2))
                .cornerRadius(8)
                .disabled(true)
        }
    }
    
    private var bioAndLinksSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let bio = user.bio, !bio.isEmpty {
                HStack {
                    Text(bio)
                        .font(.system(size: 15, weight: .regular, design: .rounded))
                        .foregroundColor(.black)
                        .lineLimit(nil)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(2)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.bottom, bio.isEmpty ? 0 : 8)
            }
            
            // Website links (Instagram style)
            if let websiteLinks = user.website_links, !websiteLinks.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(websiteLinks.prefix(2), id: \.self) { website in
                        HStack {
                            let urlString = website.hasPrefix("http") ? website : "https://\(website)"
                            if let url = URL(string: urlString) {
                                Link(destination: url) {
                                    Text(website)
                                        .font(.system(size: 15, weight: .regular, design: .rounded))
                                        .foregroundColor(.blue)
                                        .underline()
                                }
                            } else {
                                Text(website)
                                    .font(.system(size: 15, weight: .regular, design: .rounded))
                                    .foregroundColor(.blue)
                                    .underline()
                            }
                            Spacer()
                        }
                    }
                    
                    if websiteLinks.count > 2 {
                        HStack {
                            Text("and \(websiteLinks.count - 2) more")
                                .font(.system(size: 15, weight: .regular, design: .rounded))
                                .foregroundColor(.gray)
                            Spacer()
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .padding(.bottom, 20)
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

#Preview {
    UserProfileView(userID: UUID())
        .environmentObject(AuthViewModel())
} 
