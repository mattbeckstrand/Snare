import SwiftUI

struct UserProfileView: View {
    let userID: UUID
    @StateObject private var viewModel = UserProfileViewModel()
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedFavoritesTab: FavoritesTab = .songs
    @State private var selectedSong: Song? = nil
    @State private var selectedAlbum: Album? = nil
    @State private var selectedArtist: IdentifiableString? = nil
    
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
        ZStack {
            Color.white.ignoresSafeArea()
            
            if viewModel.isLoading {
                ProgressView("Loading...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let user = viewModel.user {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // Profile header - matching ProfileHeaderView style
                        OtherUserProfileHeaderView(
                            user: user,
                            viewModel: viewModel,
                            userID: userID
                        )
                        .environmentObject(authViewModel)
                        
                        // Favorites section - matching FavoritesView style
                        OtherUserFavoritesView(
                            viewModel: viewModel,
                            selectedFavoritesTab: $selectedFavoritesTab,
                            selectedSong: $selectedSong,
                            selectedAlbum: $selectedAlbum,
                            selectedArtist: $selectedArtist
                        )
                        .environmentObject(authViewModel)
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
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedSong) { song in
            OtherUserSongDetailView(
                song: song,
                userFavorite: viewModel.favoriteSongs.first { convertToSong($0) == song },
                onDone: { selectedSong = nil }
            )
            .environmentObject(authViewModel)
        }
        .sheet(item: $selectedAlbum) { album in
            OtherUserAlbumDetailView(
                album: album,
                userFavorite: viewModel.favoriteAlbums.first { convertToAlbum($0) == album },
                onDone: { selectedAlbum = nil }
            )
            .environmentObject(authViewModel)
        }
        .sheet(item: $selectedArtist) { artist in
            OtherUserArtistDetailView(
                artist: artist.value,
                userFavorite: viewModel.favoriteArtists.first { $0.artist == artist.value },
                onDone: { selectedArtist = nil }
            )
            .environmentObject(authViewModel)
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
    
    // Helper functions to convert UserFavorite to Song/Album
    private func convertToSong(_ favorite: UserFavorite) -> Song? {
        guard let title = favorite.title,
              let artist = favorite.artist,
              let album = favorite.album else { return nil }
        
        // Extract album art URL from metadata if available
        var albumArtUrl = ""
        if let metadata = favorite.itemMetadata,
           let data = metadata.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let artUrl = json["albumArtUrl"] as? String {
            albumArtUrl = artUrl
        }
        
        return Song(
            id: UUID(),
            title: title,
            artist: artist,
            album: album,
            albumArtUrl: albumArtUrl,
            duration: 0,
            genre: nil,
            releaseDate: nil,
            createdAt: favorite.createdAt,
            spotifyId: nil,
            appleMusicId: nil,
            previewUrl: nil,
            externalUrls: nil,
            playedAt: nil
        )
    }
    
    private func convertToAlbum(_ favorite: UserFavorite) -> Album? {
        guard let title = favorite.title,
              let artist = favorite.artist else { return nil }
        
        // Extract artwork URL from metadata if available
        var artworkUrl = ""
        if let metadata = favorite.itemMetadata,
           let data = metadata.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let artUrl = json["artworkUrl"] as? String {
            artworkUrl = artUrl
        }
        
        return Album(
            id: UUID(),
            title: title,
            artist: artist,
            artworkUrl: artworkUrl,
            releaseDate: nil,
            totalTracks: nil,
            genres: nil,
            createdAt: favorite.createdAt,
            appleMusicId: nil,
            spotifyId: nil,
            previewUrl: nil,
            externalUrls: nil
        )
    }
}

// MARK: - Other User Profile Header
struct OtherUserProfileHeaderView: View {
    let user: Profile
    @ObservedObject var viewModel: UserProfileViewModel
    let userID: UUID
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        VStack(spacing: 24) {
            // Avatar and name
            VStack(spacing: 16) {
                ProfileAvatar.extraLarge(avatarUrl: user.avatarURL)
                
                VStack(spacing: 8) {
                    if let name = user.displayName ?? user.username {
                        Text(name)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundColor(.black)
                    }
                    
                    if let bio = user.bio, !bio.isEmpty {
                        Text(bio)
                            .font(.system(size: 16, design: .rounded))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                }
            }
            
            // Stats and relationship section
            HStack(spacing: 40) {
                VStack(spacing: 4) {
                    Text("\(viewModel.followers.count)")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                    Text("Followers")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                }
                
                VStack(spacing: 4) {
                    Text("\(viewModel.following.count)")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                    Text("Following")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                }
                
                if viewModel.relationshipStatus != .isSelf {
                    relationshipButton
                }
            }
            
            // Links section
            if let links = user.website_links, !links.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(links, id: \.self) { link in
                        if let url = URL(string: link), !link.isEmpty {
                            Link(link, destination: url)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.blue)
                                .lineLimit(1)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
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
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(Color.gray)
            .cornerRadius(20)
        case .notFollowing:
            Button("Follow") {
                Task {
                    await viewModel.followUser(targetUserID: userID)
                }
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(Color.blue)
            .cornerRadius(20)
        case .isSelf:
            EmptyView()
        case .pending:
            Button("Pending") { }
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.gray)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(Color.gray.opacity(0.2))
                .cornerRadius(20)
                .disabled(true)
        }
    }
}

// MARK: - Other User Favorites View
struct OtherUserFavoritesView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var selectedFavoritesTab: UserProfileView.FavoritesTab
    @Binding var selectedSong: Song?
    @Binding var selectedAlbum: Album?
    @Binding var selectedArtist: IdentifiableString?
    @EnvironmentObject var authViewModel: AuthViewModel

    var body: some View {
        VStack(spacing: 0) {
            // Favorites header
            HStack {
                Text("Favorites")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
            
            // Icon-based favorites navigation
            HStack(spacing: 16) {
                ForEach(UserProfileView.FavoritesTab.allCases, id: \.self) { tab in
                    Button(action: { 
                        withAnimation(.easeInOut(duration: 0.25)) {
                            selectedFavoritesTab = tab
                        }
                    }) {
                        VStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(selectedFavoritesTab == tab ? Color.black : Color.gray.opacity(0.1))
                                    .frame(width: 60, height: 60)
                                
                                Image(systemName: tab.icon)
                                    .font(.system(size: 24, weight: .medium))
                                    .foregroundColor(selectedFavoritesTab == tab ? .white : .gray)
                            }
                            
                            Text(tab.label)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundColor(selectedFavoritesTab == tab ? .black : .gray)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            
            // Content based on selection
            VStack(alignment: .leading, spacing: 0) {
                switch selectedFavoritesTab {
                case .songs:
                    OtherUserFavoriteSongsSection(
                        viewModel: viewModel,
                        selectedSong: $selectedSong
                    )
                case .albums:
                    OtherUserFavoriteAlbumsSection(
                        viewModel: viewModel,
                        selectedAlbum: $selectedAlbum
                    )
                case .artists:
                    OtherUserFavoriteArtistsSection(
                        viewModel: viewModel,
                        selectedArtist: $selectedArtist
                    )
                }
            }
            .padding(.top, 16)
        }
    }
}

#Preview {
    UserProfileView(userID: UUID())
        .environmentObject(AuthViewModel())
} 
