import SwiftUI

struct UnifiedProfileSheetManager: View {
    let sheet: UnifiedProfileView.ActiveSheet
    let isCurrentUser: Bool
    
    @ObservedObject var viewModel: ProfileViewModel
    @ObservedObject var userProfileViewModel: UserProfileViewModel
    @Binding var songRatings: [UUID: Double]
    @Binding var albumRatings: [String: Double]
    @Binding var artistRatings: [String: Double]
    @Binding var selectedSong: Song?
    @Binding var selectedAlbum: Album?
    @Binding var selectedArtist: String?
    @EnvironmentObject var authViewModel: AuthViewModel
    
    @ViewBuilder
    var body: some View {
        switch sheet {
        case .musicHistory:
            if isCurrentUser {
                ModernListeningHistoryView(viewModel: viewModel)
            } else {
                ModernListeningHistoryView(viewModel: userProfileViewModel)
            }
            
        case .recentlyPlayed:
            if isCurrentUser {
                // Local RecentlyPlayedView for current user
                CurrentUserRecentlyPlayedView(viewModel: viewModel)
            } else {
                // For friends, show their recent plays in a similar format
                FriendRecentPlaysView(viewModel: userProfileViewModel)
            }
            
        case .editProfile:
            if isCurrentUser {
                SettingsView()
                    .environmentObject(viewModel)
            } else {
                // Friends can't edit profiles, but this shouldn't be called
                EmptyView()
            }
            
        case .followRequests:
            if isCurrentUser {
                NotificationView()
                    .environmentObject(DeepLinkService.shared)
            } else {
                // Friends can't see follow requests
                EmptyView()
            }
            
        case .followers:
            FollowListView(profiles: userProfileViewModel.followers, listType: .followers)
            
        case .following:
            FollowListView(profiles: userProfileViewModel.following, listType: .following)
            
        case .favoriteSongs:
            if isCurrentUser {
                FavoriteSongsView(
                    favoriteSongs: $viewModel.favoriteSongs,
                    ratings: $songRatings,
                    profileViewModel: viewModel,
                    onSelect: { song in selectedSong = song },
                    onDelete: { song in
                        Task {
                            await viewModel.removeFavoriteSong(song)
                        }
                    },
                    onUpdate: {
                        Task {
                            await viewModel.fetchFavorites()
                        }
                    }
                )
            } else {
                // Friend's favorite songs - read-only
                FriendFavoriteSongsDetailView(
                    favorites: userProfileViewModel.favoriteSongs,
                    onSelect: { song in selectedSong = song }
                )
            }
            
        case .favoriteAlbums:
            if isCurrentUser {
                FavoriteAlbumsView(
                    favoriteAlbums: $viewModel.favoriteAlbums,
                    ratings: $albumRatings,
                    profileViewModel: viewModel,
                    onSelect: { album in selectedAlbum = album },
                    onDelete: { album in
                        Task {
                            await viewModel.removeFavoriteAlbum(album)
                        }
                    },
                    onUpdate: {
                        Task {
                            await viewModel.fetchFavorites()
                        }
                    }
                )
            } else {
                // Friend's favorite albums - read-only
                FriendFavoriteAlbumsDetailView(
                    favorites: userProfileViewModel.favoriteAlbums,
                    onSelect: { album in selectedAlbum = album }
                )
            }
            
        case .favoriteArtists:
            if isCurrentUser {
                FavoriteArtistsView(
                    favoriteArtists: $viewModel.favoriteArtists,
                    ratings: $artistRatings,
                    profileViewModel: viewModel,
                    onSelect: { artist in selectedArtist = artist },
                    onDelete: { artist in
                        Task {
                            await viewModel.removeFavoriteArtist(artist)
                        }
                    },
                    onUpdate: {
                        Task {
                            await viewModel.fetchFavorites()
                        }
                    }
                )
            } else {
                // Friend's favorite artists - read-only
                FriendFavoriteArtistsDetailView(
                    favorites: userProfileViewModel.favoriteArtists,
                    onSelect: { artist in selectedArtist = artist }
                )
            }
        }
    }
}

// MARK: - Current User Recently Played View
struct CurrentUserRecentlyPlayedView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedSong: Song? = nil
    @State private var showActionDialog = false
    @State private var showReviewModal = false
    @State private var showDiscoverySheet = false
    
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
                            
                            Text("Your latest music activity")
                                .appTextStyle(.body)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        
                        FrostedIconButton(systemName: "chevron.left", action: { dismiss() })
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 20)
                    
                    // Content
                    if viewModel.listeningHistory.isEmpty {
                        emptyStateView
                    } else {
                        recentlyPlayedList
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
        .sheet(isPresented: $showDiscoverySheet) {
            if let song = selectedSong {
                ShareDiscoverySheet(song: song) {
                    showDiscoverySheet = false
                }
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
            Button("Review Song") {
                showReviewModal = true
            }
            Button("Add to Discovery") {
                showDiscoverySheet = true
            }
            Button("Cancel", role: .cancel) { }
        }
        .onChange(of: selectedSongForDetail) { newValue in
            print("🎵 selectedSongForDetail changed to: \(newValue?.title ?? "nil")")
        }
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 24) {
            Image(systemName: "music.note.list")
                .appTextStyle(.display)
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text("No recent activity")
                    .appTextStyle(.headline)
                    .foregroundColor(.primary)
                
                Text("Start listening to music to see your recent activity here")
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
    
    private var recentlyPlayedList: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(Array(viewModel.listeningHistory.prefix(50).enumerated()), id: \.element.id) { index, entry in
                    if let song = entry.song {
                        recentlyPlayedRow(song: song, timestamp: entry.timestamp, index: index)
                            .padding(.horizontal, 20)
                    }
                }
            }
            .padding(.vertical, 20)
        }
        .refreshable {
            await viewModel.fetchListeningHistory()
        }
    }
    
    private func recentlyPlayedRow(song: Song, timestamp: Date, index: Int) -> some View {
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
                
                HStack(spacing: 8) {
                    Text(formatTimestamp(timestamp))
                        .appTextStyle(.caption)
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
        .contentShape(Rectangle())
        .onTapGesture {
            print("🎵 Row tapped for song: \(song.title)")
            selectedSongForDetail = song
        }
        .onLongPressGesture {
            print("📱 Long press for song: \(song.title)")
            selectedSong = song
            showActionDialog = true
        }
    }
    
    private func formatTimestamp(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Friend Recent Plays View
struct FriendRecentPlaysView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            VStack {
                if viewModel.listeningHistory.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "music.note")
                            .appTextStyle(.display)
                            .foregroundColor(.gray.opacity(0.4))
                        Text("No recent plays")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 16) {
                            ForEach(viewModel.listeningHistory.prefix(50)) { entry in
                                if let song = entry.song {
                                    SongRow(
                                        song: song,
                                        timestamp: entry.timestamp,
                                        source: entry.source,
                                        onAlbumArtTapped: {
                                            // Handle tap
                                        }
                                    )
                                    .padding(.horizontal, 20)
                                }
                            }
                        }
                        .padding(.vertical, 24)
                    }
                }
            }
            .navigationTitle("\(viewModel.user?.displayName ?? "User")'s Recent Plays")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Friend Card Components
struct FriendSongCard: View {
    let favorite: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                if let song = favorite.toSong() {
                    MusicArtworkView(song: song)
                        .frame(width: 120, height: 120)
                        .cornerRadius(12)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(song.title)
                            .appTextStyle(.secondary)
                            .foregroundColor(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        
                        Text(song.artist)
                            .appTextStyle(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(width: 120)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct FriendAlbumCard: View {
    let favorite: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                if let album = favorite.toAlbum() {
                    AlbumArtworkView(albumName: album.title, artistName: album.artist)
                        .frame(width: 120, height: 120)
                        .cornerRadius(12)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(album.title)
                            .appTextStyle(.secondary)
                            .foregroundColor(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        
                        Text(album.artist)
                            .appTextStyle(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(width: 120)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct FriendArtistCard: View {
    let favorite: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                if let artistName = favorite.title {
                    ArtistArtworkView(artistName: artistName)
                        .frame(width: 120, height: 120)
                        .cornerRadius(12)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(artistName)
                            .appTextStyle(.secondary)
                            .foregroundColor(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
            }
            .frame(width: 120)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Friend Favorite Detail Views
struct FriendFavoriteSongsDetailView: View {
    let favorites: [UserFavorite]
    let onSelect: (Song) -> Void
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            VStack {
                if favorites.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "music.note")
                            .appTextStyle(.display)
                            .foregroundColor(.gray.opacity(0.4))
                        Text("No favorite songs")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), spacing: 16) {
                            ForEach(favorites, id: \.id) { favorite in
                                FriendSongCard(
                                    favorite: favorite,
                                    onTap: {
                                        if let song = favorite.toSong() {
                                            onSelect(song)
                                        }
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 24)
                    }
                }
            }
            .navigationTitle("Favorite Songs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

struct FriendFavoriteAlbumsDetailView: View {
    let favorites: [UserFavorite]
    let onSelect: (Album) -> Void
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            VStack {
                if favorites.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "square.stack")
                            .appTextStyle(.display)
                            .foregroundColor(.gray.opacity(0.4))
                        Text("No favorite albums")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), spacing: 16) {
                            ForEach(favorites, id: \.id) { favorite in
                                FriendAlbumCard(
                                    favorite: favorite,
                                    onTap: {
                                        if let album = favorite.toAlbum() {
                                            onSelect(album)
                                        }
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 24)
                    }
                }
            }
            .navigationTitle("Favorite Albums")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

struct FriendFavoriteArtistsDetailView: View {
    let favorites: [UserFavorite]
    let onSelect: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            VStack {
                if favorites.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "person.2.fill")
                            .appTextStyle(.display)
                            .foregroundColor(.gray.opacity(0.4))
                        Text("No favorite artists")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), spacing: 16) {
                            ForEach(favorites, id: \.id) { favorite in
                                FriendArtistCard(
                                    favorite: favorite,
                                    onTap: {
                                        if let artistName = favorite.title {
                                            onSelect(artistName)
                                        }
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 24)
                    }
                }
            }
            .navigationTitle("Favorite Artists")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
} 