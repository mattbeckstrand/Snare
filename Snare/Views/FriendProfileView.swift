import SwiftUI
import Combine

struct FriendProfileView: View {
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
                    // Determine whether the viewer is allowed to see full profile content
                    let isPrivate = user.privacy_settings?.is_private_account ?? false
                    let canViewProfile = !isPrivate || viewModel.relationshipStatus == .following || viewModel.relationshipStatus == .isSelf

                    ScrollView {
                        LazyVStack(spacing: 0) {
                            // Profile header (read-only version)
                            FriendProfileHeaderView(
                                user: user,
                                viewModel: viewModel,
                                userID: userID,
                                activeSheet: $activeSheet,
                                canViewProfile: canViewProfile
                            )
                            .environmentObject(authViewModel)
                            
                            if canViewProfile {
                                // Favorites section (read-only version)
                                FriendFavoritesView(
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
                            } else {
                                Spacer(minLength: 60)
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
                                Spacer(minLength: 60)
                            }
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
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .task {
            guard let currentUserID = authViewModel.user?.id else { return }
            await viewModel.loadData(for: userID, currentUserID: currentUserID)
        }
        .sheet(item: $activeSheet) { sheet in
            FriendProfileSheetManager(
                sheet: sheet,
                viewModel: viewModel,
                selectedSong: $selectedSong,
                selectedAlbum: $selectedAlbum,
                selectedArtist: $selectedArtist
            )
            .environmentObject(authViewModel)
        }
        // Present separate review feeds
        .fullScreenCover(isPresented: $showSongReviews) {
            NavigationView {
                SimpleReviewFeed.userReviews(
                    userId: viewModel.user?.id ?? "",
                    title: "\(viewModel.user?.displayName ?? viewModel.user?.username ?? "User")'s Song Reviews",
                    onReviewTapped: { review, profile in
                        // Handle review tap
                    }
                )
            }
        }
        .fullScreenCover(isPresented: $showAlbumReviews) {
            NavigationView {
                SimpleReviewFeed.userReviews(
                    userId: viewModel.user?.id ?? "",
                    title: "\(viewModel.user?.displayName ?? viewModel.user?.username ?? "User")'s Album Reviews",
                    onReviewTapped: { review, profile in
                        // Handle review tap
                    }
                )
            }
        }
        .fullScreenCover(isPresented: $showArtistReviews) {
            NavigationView {
                SimpleReviewFeed.userReviews(
                    userId: viewModel.user?.id ?? "",
                    title: "\(viewModel.user?.displayName ?? viewModel.user?.username ?? "User")'s Artist Reviews",
                    onReviewTapped: { review, profile in
                        // Handle review tap
                    }
                )
            }
        }
    }
}

// MARK: - Friend Profile Header View
struct FriendProfileHeaderView: View {
    let user: Profile
    @ObservedObject var viewModel: UserProfileViewModel
    let userID: UUID
    @Binding var activeSheet: FriendProfileView.ActiveSheet?
    @EnvironmentObject var authViewModel: AuthViewModel
    let canViewProfile: Bool
    
    var body: some View {
        VStack(spacing: 0) {
            // Main profile section - Instagram style (matching ProfileHeaderView)
            VStack(spacing: 16) {
                // Top row: Profile pic + stats
                HStack(alignment: .center, spacing: 0) {
                    // Left side: Profile image and name
                    VStack(spacing: 8) {
                        ProfileAvatar.extraLarge(avatarUrl: user.avatarURL)
                        
                        Text(user.displayName ?? user.username ?? "Unknown")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundColor(.black)
                            .multilineTextAlignment(.center)
                    }
                    .frame(width: 100)
                    
                    Spacer()
                    
                    if canViewProfile {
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
                }
                .padding(.horizontal, 20)
                
                // Action buttons row (Instagram style) - Follow/Unfollow button
                HStack(spacing: 12) {
                    Button(action: {
                        Task {
                            switch viewModel.relationshipStatus {
                            case .notFollowing:
                                await viewModel.followUser(targetUserID: userID)
                            case .following:
                                await viewModel.unfollowUser(targetUserID: userID)
                            case .pending:
                                // Could implement cancel follow request here
                                break
                            case .isSelf:
                                // Could navigate to edit profile
                                break
                            }
                        }
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: followButtonIcon)
                                .font(.system(size: 14, weight: .medium))
                            Text(followButtonText)
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundColor(followButtonTextColor)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(followButtonBackgroundColor)
                        .cornerRadius(8)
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
                .padding(.bottom, 8)
            }
            
            // Website links (Instagram style)
            if let websiteLinks = user.website_links, !websiteLinks.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(websiteLinks.prefix(2), id: \.self) { website in
                        HStack {
                            Text(website)
                                .font(.system(size: 14, weight: .regular, design: .rounded))
                                .foregroundColor(.blue)
                                .lineLimit(1)
                            Spacer()
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
        }
    }
    
    // Follow button state
    private var followButtonText: String {
        switch viewModel.relationshipStatus {
        case .notFollowing:
            return "Follow"
        case .following:
            return "Following"
        case .pending:
            return "Requested"
        case .isSelf:
            return "Edit Profile"
        }
    }
    
    private var followButtonIcon: String {
        switch viewModel.relationshipStatus {
        case .notFollowing:
            return "person.badge.plus"
        case .following:
            return "person.badge.checkmark"
        case .pending:
            return "person.badge.clock"
        case .isSelf:
            return "pencil"
        }
    }
    
    private var followButtonTextColor: Color {
        switch viewModel.relationshipStatus {
        case .notFollowing:
            return .white
        case .following, .pending, .isSelf:
            return .black
        }
    }
    
    private var followButtonBackgroundColor: Color {
        switch viewModel.relationshipStatus {
        case .notFollowing:
            return .blue
        case .following, .pending, .isSelf:
            return Color(.systemGray6)
        }
    }
}

// MARK: - Friend Favorites View
struct FriendFavoritesView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var selectedFavoritesTab: FriendProfileView.FavoritesTab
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
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 0) {
            // Clean header without search (read-only)
            HStack {
                Text("Favorites")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            
            // Instagram-style tab bar
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(FriendProfileView.FavoritesTab.allCases, id: \.self) { tab in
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
            
            // Content based on selection (read-only versions)
            VStack(alignment: .leading, spacing: 0) {
                switch selectedFavoritesTab {
                case .songs:
                    FriendFavoriteSongsSection(
                        viewModel: viewModel,
                        selectedSong: $selectedSong
                    )
                case .albums:
                    FriendFavoriteAlbumsSection(
                        viewModel: viewModel,
                        selectedAlbum: $selectedAlbum
                    )
                case .artists:
                    FriendFavoriteArtistsSection(
                        viewModel: viewModel,
                        selectedArtist: $selectedArtist
                    )
                }
            }
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                // Trigger refresh when app becomes active
                refreshTrigger.toggle()
            }
        }
    }
}

// MARK: - Friend Profile Sheet Manager
struct FriendProfileSheetManager: View {
    let sheet: FriendProfileView.ActiveSheet
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var selectedSong: Song?
    @Binding var selectedAlbum: Album?
    @Binding var selectedArtist: String?
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        switch sheet {
        case .followers:
            FollowListView(profiles: viewModel.followers, listType: .followers)
        case .following:
            FollowListView(profiles: viewModel.following, listType: .following)
        case .favoriteSongs:
            // Show read-only favorite songs
            Text("Favorite Songs")
        case .favoriteAlbums:
            // Show read-only favorite albums
            Text("Favorite Albums")
        case .favoriteArtists:
            // Show read-only favorite artists
            Text("Favorite Artists")
        }
    }
}

// MARK: - Friend Favorite Sections (Read-only versions)
struct FriendFavoriteSongsSection: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var selectedSong: Song?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if viewModel.favoriteSongs.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "music.note")
                        .font(.system(size: 48))
                        .foregroundColor(.gray.opacity(0.4))
                    Text("No favorite songs yet")
                        .font(.system(size: 18, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 60)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                    ForEach(viewModel.favoriteSongs, id: \.id) { favorite in
                        FriendSongCard(
                            favorite: favorite,
                            onTap: {
                                if let song = favorite.toSong() {
                                    selectedSong = song
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
            }
        }
    }
}

struct FriendFavoriteAlbumsSection: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var selectedAlbum: Album?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if viewModel.favoriteAlbums.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "square.stack")
                        .font(.system(size: 48))
                        .foregroundColor(.gray.opacity(0.4))
                    Text("No favorite albums yet")
                        .font(.system(size: 18, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 60)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                    ForEach(viewModel.favoriteAlbums, id: \.id) { favorite in
                        FriendAlbumCard(
                            favorite: favorite,
                            onTap: {
                                if let album = favorite.toAlbum() {
                                    selectedAlbum = album
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
            }
        }
    }
}

struct FriendFavoriteArtistsSection: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var selectedArtist: String?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if viewModel.favoriteArtists.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 48))
                        .foregroundColor(.gray.opacity(0.4))
                    Text("No favorite artists yet")
                        .font(.system(size: 18, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 60)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                    ForEach(viewModel.favoriteArtists, id: \.id) { favorite in
                        FriendArtistCard(
                            favorite: favorite,
                            onTap: {
                                if let artistName = favorite.title {
                                    selectedArtist = artistName
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
            }
        }
    }
}

// MARK: - Friend Card Components (Read-only versions)
struct FriendSongCard: View {
    let favorite: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                // Album art
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.1))
                        .aspectRatio(1, contentMode: .fit)
                    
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
                            Image(systemName: "music.note")
                                .font(.system(size: 24))
                                .foregroundColor(.gray)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    } else {
                        Image(systemName: "music.note")
                            .font(.system(size: 24))
                            .foregroundColor(.gray)
                    }
                    
                    // Review indicator
                    if favorite.review != nil || favorite.rating != nil {
                        VStack {
                            HStack {
                                Spacer()
                                HStack(spacing: 4) {
                                    Image(systemName: "text.bubble.fill")
                                        .font(.system(size: 10))
                                    if let rating = favorite.rating {
                                        Text("\(rating)")
                                            .font(.system(size: 10, weight: .bold))
                                    }
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Color.black.opacity(0.7))
                                .cornerRadius(8)
                                .padding(8)
                            }
                            Spacer()
                        }
                    }
                }
                
                // Song info
                VStack(spacing: 2) {
                    Text(favorite.title ?? "Unknown")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.black)
                        .lineLimit(1)
                    
                    if let artist = favorite.artist {
                        Text(artist)
                            .font(.system(size: 11, design: .rounded))
                            .foregroundColor(.gray)
                            .lineLimit(1)
                    }
                }
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct FriendAlbumCard: View {
    let favorite: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                // Album art
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.1))
                        .aspectRatio(1, contentMode: .fit)
                    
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
                            Image(systemName: "square.stack")
                                .font(.system(size: 24))
                                .foregroundColor(.gray)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    } else {
                        Image(systemName: "square.stack")
                            .font(.system(size: 24))
                            .foregroundColor(.gray)
                    }
                    
                    // Review indicator
                    if favorite.review != nil || favorite.rating != nil {
                        VStack {
                            HStack {
                                Spacer()
                                HStack(spacing: 4) {
                                    Image(systemName: "text.bubble.fill")
                                        .font(.system(size: 10))
                                    if let rating = favorite.rating {
                                        Text("\(rating)")
                                            .font(.system(size: 10, weight: .bold))
                                    }
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Color.black.opacity(0.7))
                                .cornerRadius(8)
                                .padding(8)
                            }
                            Spacer()
                        }
                    }
                }
                
                // Album info
                VStack(spacing: 2) {
                    Text(favorite.title ?? "Unknown")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.black)
                        .lineLimit(1)
                    
                    if let artist = favorite.artist {
                        Text(artist)
                            .font(.system(size: 11, design: .rounded))
                            .foregroundColor(.gray)
                            .lineLimit(1)
                    }
                }
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct FriendArtistCard: View {
    let favorite: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                // Artist artwork or placeholder
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.1))
                        .aspectRatio(1, contentMode: .fit)
                    let artUrl: String? = {
                        if let metadata = favorite.itemMetadata,
                           let data = metadata.data(using: .utf8),
                           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                           let artUrl = json["artistArtUrl"] as? String, !artUrl.isEmpty {
                            return artUrl
                        }
                        return nil
                    }()
                    
                    ArtistArtworkView(
                        artistName: favorite.title ?? favorite.artist ?? "Unknown Artist",
                        artworkUrl: artUrl
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    // Review indicator
                    if favorite.review != nil || favorite.rating != nil {
                        VStack {
                            HStack {
                                Spacer()
                                HStack(spacing: 4) {
                                    Image(systemName: "text.bubble.fill")
                                        .font(.system(size: 10))
                                    if let rating = favorite.rating {
                                        Text("\(rating)")
                                            .font(.system(size: 10, weight: .bold))
                                    }
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Color.black.opacity(0.7))
                                .cornerRadius(8)
                                .padding(8)
                            }
                            Spacer()
                        }
                    }
                }
                // Artist info
                Text(favorite.title ?? "Unknown Artist")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
} 