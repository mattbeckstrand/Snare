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
    
    // State for showing various sheets
    @State private var showMusicHistory: Bool = false
    @State private var showEditProfile: Bool = false
    @State private var selectedFavoritesTab: FavoritesTab = .songs
    @State private var showFavoriteSongs: Bool = false
    @State private var showFavoriteAlbums: Bool = false
    @State private var showFavoriteArtists: Bool = false
    @State private var selectedSong: Song? = nil
    @State private var showSongDetail: Bool = false
    @State private var selectedAlbum: Album? = nil
    @State private var showAlbumDetail: Bool = false
    @State private var selectedArtist: IdentifiableString? = nil
    @State private var showArtistDetail: Bool = false
    @State private var showFollowRequests: Bool = false
    @State private var showFollowers: Bool = false
    @State private var showFollowing: Bool = false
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
                        ProfileHeaderView(viewModel: viewModel, showMusicHistory: $showMusicHistory, showEditProfile: $showEditProfile, showFollowRequests: $showFollowRequests, showFollowers: $showFollowers, showFollowing: $showFollowing)
                        
                        // Music overview cards
                        musicOverviewSection
                            .padding(.vertical, 24)
                        
                        // Favorites section
                        FavoritesView(
                            profileViewModel: viewModel,
                            selectedFavoritesTab: $selectedFavoritesTab,
                            selectedSong: $selectedSong,
                            showSongDetail: $showSongDetail,
                            selectedAlbum: $selectedAlbum,
                            showAlbumDetail: $showAlbumDetail,
                            selectedArtist: $selectedArtist,
                            showArtistDetail: $showArtistDetail,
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
        .sheet(isPresented: $showMusicHistory) {
            ModernListeningHistoryView()
        }
        .sheet(isPresented: $showFavoriteSongs) {
            FavoriteSongsView(favoriteSongs: $viewModel.favoriteSongs, onSelect: { song in selectedSong = song; showSongDetail = true })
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
                print("[DEBUG] ProfileView: Song detail sheet dismissed, clearing search and triggering refresh")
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
        .sheet(isPresented: $showFavoriteAlbums) {
            FavoriteAlbumsView(favoriteAlbums: $viewModel.favoriteAlbums, onSelect: { album in selectedAlbum = album; showAlbumDetail = true })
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
                print("[DEBUG] ProfileView: Album detail sheet dismissed, clearing search and triggering refresh")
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
        .sheet(isPresented: $showFavoriteArtists) {
            FavoriteArtistsView(favoriteArtists: $viewModel.favoriteArtists, onSelect: { artist in selectedArtist = IdentifiableString(artist); showArtistDetail = true })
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
                print("[DEBUG] ProfileView: Artist detail sheet dismissed, clearing search and triggering refresh")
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
        .sheet(isPresented: $showEditProfile) {
            ProfileEditView()
                .environmentObject(viewModel)
                .environmentObject(authViewModel)
        }
        .sheet(isPresented: $showFollowRequests) {
            FollowRequestView()
        }
        .sheet(isPresented: $showFollowers) {
            FollowListView(profiles: viewModel.followers, listType: .followers)
        }
        .sheet(isPresented: $showFollowing) {
            FollowListView(profiles: viewModel.following, listType: .following)
        }
        .onAppear {
            print("[Debug] ProfileView: .onAppear triggered.")
            Task {
                if viewModel.favoriteSongs.isEmpty &&
                   viewModel.favoriteAlbums.isEmpty &&
                   viewModel.favoriteArtists.isEmpty {
                    print("[Debug] ProfileView: Fetching favorites.")
                    await viewModel.fetchFavorites()
                }
                if viewModel.listeningHistory.isEmpty {
                    print("[Debug] ProfileView: Fetching listening history.")
                    await viewModel.fetchListeningHistory()
                }

            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            print("[Debug] ProfileView: App entering foreground, refreshing favorites data.")
            Task {
                await viewModel.refreshFavoritesData()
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
                    action: { showFavoriteSongs = true }
                )
                
                OverviewCard(
                    title: "Albums",
                    count: viewModel.favoriteAlbums.count,
                    icon: "opticaldisc",
                    action: { showFavoriteAlbums = true }
                )
                
                OverviewCard(
                    title: "Artists",
                    count: viewModel.favoriteArtists.count,
                    icon: "person.2",
                    action: { showFavoriteArtists = true }
                )
                
                OverviewCard(
                    title: "History",
                    count: viewModel.listeningHistory.count,
                    icon: "clock",
                    action: { showMusicHistory = true }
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
