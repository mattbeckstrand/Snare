import SwiftUI
import Combine
import PhotosUI

#if canImport(UIKit)
import UIKit
#endif

struct EditableProfile: Identifiable {
    var id: String { userID }
    var userID: String
    var name: String
    var bio: String
    var image: UIImage?
}

struct IdentifiableString: Identifiable, Equatable {
    let id: String
    var value: String
    init(_ value: String) {
        self.value = value
        self.id = value
    }
}

struct ProfileView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var musicPlatformAuthViewModel: MusicPlatformAuthViewModel
    @StateObject private var viewModel = ProfileViewModel()
    
    enum ActiveSheet: Identifiable {
        case musicHistory, editProfile, followRequests, followers, following
        case favoriteSongs, favoriteAlbums, favoriteArtists
        
        var id: Self { self }
    }
    
    // State for showing various sheets
    @State private var activeSheet: ActiveSheet?
    @State private var selectedFavoritesTab: FavoritesTab = .songs
    @State private var selectedSong: Song? = nil
    @State private var selectedAlbum: Album? = nil
    @State private var selectedArtist: IdentifiableString? = nil
    @State private var refreshTrigger: Bool = false

    
    enum FavoritesTab: String, CaseIterable {
        case songs, albums, artists
        var icon: String {
            switch self {
            case .songs: return "music.note"
            case .albums: return "opticaldisc"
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
                
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // Clean profile header
                        ProfileHeaderView(
                            viewModel: viewModel,
                            activeSheet: $activeSheet
                        )
                        
                        // Music overview cards
                        musicOverviewSection
                            .padding(.vertical, 24)
                        
                        // Favorites section
                        FavoritesView(
                            profileViewModel: viewModel,
                            selectedFavoritesTab: $selectedFavoritesTab,
                            selectedSong: $selectedSong,
                            selectedAlbum: $selectedAlbum,
                            selectedArtist: $selectedArtist,
                            refreshTrigger: $refreshTrigger
                        )
                        .padding(.bottom, 32)
                    }
                }
                .refreshable {
                    Task {
                        await viewModel.fetchFavorites()
                        await viewModel.fetchListeningHistory()
                    }

                }
                .padding(.vertical)
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .musicHistory:
                ModernListeningHistoryView()
            case .editProfile:
                ProfileEditView()
                    .environmentObject(viewModel)
                    .environmentObject(authViewModel)
            case .followRequests:
                FollowRequestView() // Changed from FollowRequestsView
            case .followers:
                FollowListView(profiles: viewModel.followers, listType: .followers)
            case .following:
                FollowListView(profiles: viewModel.following, listType: .following)
            case .favoriteSongs:
                FavoriteSongsView(favoriteSongs: $viewModel.favoriteSongs, onSelect: { song in selectedSong = song })
            case .favoriteAlbums:
                FavoriteAlbumsView(favoriteAlbums: $viewModel.favoriteAlbums, onSelect: { album in selectedAlbum = album })
            case .favoriteArtists:
                FavoriteArtistsView(favoriteArtists: $viewModel.favoriteArtists, onSelect: { artist in selectedArtist = IdentifiableString(artist) })
            }
        }
        .sheet(item: $selectedSong) { song in
            SongDetailView(
                song: song,
                isOwner: isCurrentUser,
                onDelete: {
                    removeSongFromFavorites(song)
                    selectedSong = nil
                },
                onDone: {
                    // Clear search and close sheet
                    viewModel.songSearchText = ""
                    viewModel.debouncedSongResults = []
                    selectedSong = nil
                },
                onUpdate: {
                    // Clear search and refresh when review/rating is updated
                    viewModel.songSearchText = ""
                    viewModel.debouncedSongResults = []
                    Task {
                        // Small delay to ensure database update completes
                        try? await Task.sleep(nanoseconds: 250_000_000) // 0.25 seconds
                        await viewModel.fetchFavorites()
                        await MainActor.run {
                            refreshTrigger.toggle()
                        }
                    }
                }
            )
            .onDisappear {
                // Clear search and trigger refresh when song detail sheet is dismissed
                viewModel.songSearchText = ""
                viewModel.debouncedSongResults = []
                Task {
                    // Small delay to ensure database updates complete
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                    await MainActor.run {
                        refreshTrigger.toggle()
                    }
                }
            }
        }
        .sheet(item: $selectedAlbum) { album in
            AlbumDetailView(
                album: album, 
                isOwner: isCurrentUser, 
                onDelete: {
                    removeAlbumFromFavorites(album)
                    selectedAlbum = nil
                },
                onDone: {
                    // Clear search and close sheet
                    viewModel.albumSearchText = ""
                    viewModel.debouncedAlbumResults = []
                    selectedAlbum = nil
                },
                onUpdate: {
                    // Clear search and refresh when review/rating is updated
                    viewModel.albumSearchText = ""
                    viewModel.debouncedAlbumResults = []
                    Task {
                        // Small delay to ensure database update completes
                        try? await Task.sleep(nanoseconds: 250_000_000) // 0.25 seconds
                        await viewModel.fetchFavorites()
                        await MainActor.run {
                            refreshTrigger.toggle()
                        }
                    }
                }
            )
            .onDisappear {
                // Clear search and trigger refresh when album detail sheet is dismissed
                viewModel.albumSearchText = ""
                viewModel.debouncedAlbumResults = []
                Task {
                    // Small delay to ensure database updates complete
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                    await MainActor.run {
                        refreshTrigger.toggle()
                    }
                }
            }
        }
        .sheet(item: $selectedArtist) { identifiable in
            ArtistDetailView(
                artist: identifiable.value,
                isOwner: isCurrentUser,
                onDelete: {
                    removeArtistFromFavorites(identifiable.value)
                    selectedArtist = nil
                },
                onDone: {
                    // Clear search and close sheet
                    viewModel.artistSearchText = ""
                    viewModel.debouncedArtistResults = []
                    selectedArtist = nil
                },
                onUpdate: {
                    // Clear search and refresh when review/rating is updated
                    viewModel.artistSearchText = ""
                    viewModel.debouncedArtistResults = []
                    Task {
                        // Small delay to ensure database update completes
                        try? await Task.sleep(nanoseconds: 250_000_000) // 0.25 seconds
                        await viewModel.fetchFavorites()
                        await MainActor.run {
                            refreshTrigger.toggle()
                        }
                    }
                }
            )
            .onDisappear {
                // Clear search and trigger refresh when artist detail sheet is dismissed
                viewModel.artistSearchText = ""
                viewModel.debouncedArtistResults = []
                Task {
                    // Small delay to ensure database updates complete
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                    await MainActor.run {
                        refreshTrigger.toggle()
                    }
                }
            }
        }
        .onAppear {
            Task {
                // Fetch user profile first (includes avatar URL)
                if viewModel.user == nil {
                    try? await viewModel.fetchUserProfile()
                }
                
                // Fetch follower info after user profile is loaded
                if viewModel.followerCount == 0 && viewModel.followingCount == 0 {
                    await viewModel.fetchFollowerInfo()
                }
                
                if viewModel.favoriteSongs.isEmpty &&
                   viewModel.favoriteAlbums.isEmpty &&
                   viewModel.favoriteArtists.isEmpty {
                    await viewModel.fetchFavorites()
                }
                if viewModel.listeningHistory.isEmpty {
                    await viewModel.fetchListeningHistory()
                }

            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            Task {
                await viewModel.refreshFavoritesData()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .followerCountsChanged)) { _ in
            Task {
                await viewModel.fetchFollowerInfo()
            }
        }
    }
    
    // MARK: - Music Overview Section
    private var musicOverviewSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Music Overview")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                Spacer()
            }
            .padding(.horizontal, 20)
            
            HStack(spacing: 16) {
                OverviewCard(
                    title: "Songs",
                    count: viewModel.favoriteSongs.count,
                    icon: "music.note",
                    action: { activeSheet = .favoriteSongs }
                )
                
                OverviewCard(
                    title: "Albums",
                    count: viewModel.favoriteAlbums.count,
                    icon: "opticaldisc",
                    action: { activeSheet = .favoriteAlbums }
                )
                
                OverviewCard(
                    title: "Artists",
                    count: viewModel.favoriteArtists.count,
                    icon: "person.2",
                    action: { activeSheet = .favoriteArtists }
                )
                
                OverviewCard(
                    title: "History",
                    count: viewModel.listeningHistory.count,
                    icon: "clock",
                    action: { activeSheet = .musicHistory }
                )
            }
            .padding(.horizontal, 20)
        }
    }
}

// MARK: - ProfileView Extension
private extension ProfileView {
    var isCurrentUser: Bool {
        return authViewModel.user?.id == viewModel.user?.id
    }
    
    func performMusicBrainzSearch(query: String) {
        guard !query.isEmpty else {
            viewModel.debouncedSongResults = []
            return
        }
        
        Task {
            do {
                let results = try await MusicBrainzService.shared.searchSongs(query: query)
                await MainActor.run {
                    self.viewModel.debouncedSongResults = results
                }
            } catch {
                // Handle search error silently
            }
        }
    }
    
    func addSongToFavorites(_ song: Song) {
        Task {
            await viewModel.addFavoriteSong(song)
        }
        viewModel.songSearchText = ""
        viewModel.debouncedSongResults = []
    }
    
    func removeSongFromFavorites(_ song: Song) {
        Task {
            await viewModel.removeFavoriteSong(song)
        }
    }
    
    func removeAlbumFromFavorites(_ album: Album) {
        Task {
            await viewModel.removeFavoriteAlbum(album)
        }
    }
    
    func removeArtistFromFavorites(_ artist: String) {
        Task {
            await viewModel.removeFavoriteArtist(artist)
        }
    }
    
    // Add search functions and add-to-favorites for albums and artists
    func searchAlbums(query: String) {
        viewModel.isSearchingAlbums = false
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            viewModel.debouncedAlbumResults = []
            return
        }
        viewModel.isSearchingAlbums = true
        Task {
            do {
                let results = try await MusicBrainzAlbumService.shared.searchAlbums(query: query)
                await MainActor.run {
                    viewModel.debouncedAlbumResults = results
                    viewModel.isSearchingAlbums = false
                }
            } catch {
                await MainActor.run {
                    viewModel.debouncedAlbumResults = []
                    viewModel.isSearchingAlbums = false
                }
            }
        }
    }
    
    func addAlbumToFavorites(_ album: Album) {
        Task {
            await viewModel.addFavoriteAlbum(album)
        }
        viewModel.albumSearchText = ""
        viewModel.debouncedAlbumResults = []
    }
    
    func searchArtists(query: String) {
        viewModel.isSearchingArtists = false
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            viewModel.debouncedArtistResults = []
            return
        }
        viewModel.isSearchingArtists = true
        Task {
            do {
                let results = try await MusicBrainzArtistService.shared.searchArtists(query: query)
                await MainActor.run {
                    viewModel.debouncedArtistResults = results
                    viewModel.isSearchingArtists = false
                }
            } catch {
                await MainActor.run {
                    viewModel.debouncedArtistResults = []
                    viewModel.isSearchingArtists = false
                }
            }
        }
    }
    
    func addArtistToFavorites(_ artist: String) {
        Task {
            await viewModel.addFavoriteArtist(artist)
        }
        viewModel.artistSearchText = ""
        viewModel.debouncedArtistResults = []
    }
}

// MARK: - Overview Card
struct OverviewCard: View {
    let title: String
    let count: Int
    let icon: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundColor(.blue)
                
                Text("\(count)")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Text(title)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Color(white: 0.98))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Modern Listening History View
struct ModernListeningHistoryView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = ProfileViewModel()
    
    var body: some View {
        NavigationView {
            VStack {
                if viewModel.listeningHistory.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "music.note.list")
                            .font(.largeTitle)
                            .foregroundColor(.gray)
                        Text("No listening history yet")
                            .font(.headline)
                            .foregroundColor(.gray)
                        Text("Your music activity will appear here")
                            .font(.subheadline)
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(viewModel.listeningHistory, id: \.id) { item in
                        HStack {
                            if let song = item.song {
                                if let url = URL(string: song.albumArtUrl), !song.albumArtUrl.isEmpty {
                                    AsyncImage(url: url) { image in
                                        image.resizable().aspectRatio(contentMode: .fill)
                                    } placeholder: {
                                        Color(.systemGray5)
                                    }
                                    .frame(width: 50, height: 50)
                                    .cornerRadius(8)
                                } else {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Color(.systemGray5))
                                        .frame(width: 50, height: 50)
                                        .overlay(
                                            Image(systemName: "music.note")
                                                .foregroundColor(.gray)
                                        )
                                }
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(song.title)
                                        .font(.headline)
                                        .lineLimit(1)
                                    Text(song.artist)
                                        .font(.subheadline)
                                        .foregroundColor(.gray)
                                        .lineLimit(1)
                                    Text(formatDate(item.timestamp))
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                                
                                Spacer()
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Listening History")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            Task {
                await viewModel.fetchListeningHistory()
            }
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let displayFormatter = DateFormatter()
        displayFormatter.dateStyle = .medium
        displayFormatter.timeStyle = .short
        return displayFormatter.string(from: date)
    }
}

#Preview {
    ProfileView()
        .environmentObject(AuthViewModel())
        .environmentObject(MusicPlatformAuthViewModel())
} 
