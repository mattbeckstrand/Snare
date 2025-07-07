import SwiftUI
import Combine
import PhotosUI

#if canImport(UIKit)
import UIKit
#endif

// Extension to make String identifiable for sheet presentations
extension String: Identifiable {
    public var id: String { self }
}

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
    @ObservedObject private var viewModel = ProfileViewModel.shared
    
    enum ActiveSheet: Identifiable {
        case musicHistory, editProfile, followRequests, followers, following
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
    
    // Ratings state for the favorite views
    @State private var songRatings: [UUID: Int] = [:]
    @State private var albumRatings: [String: Int] = [:]
    @State private var artistRatings: [String: Int] = [:]

    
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
                
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // Clean profile header
                        ProfileHeaderView(
                            viewModel: viewModel,
                            activeSheet: $activeSheet
                        )
                        
                        // Favorites section
                        FavoritesView(
                            profileViewModel: viewModel,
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
                        print("🔄 User pulled to refresh profile – initiating sync then reload")
                        await SyncManager.shared.quickSync()
                        // Force refresh all data
                        await viewModel.forceRefreshAll()
                        await loadAllRatings()
                    }
                }
                .padding(.vertical)
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear {
            Task {
                await viewModel.fetchData()
                await viewModel.fetchFavorites()
                await viewModel.fetchFollowerInfo()
                await loadAllRatings()
                // Perform a lightweight sync when the Profile tab appears so
                // the user always sees up-to-date data. The SyncManager's
                // internal 5-minute guard prevents excessive refreshes.
                if SyncManager.shared.needsSync {
                    await SyncManager.shared.quickSync()
                }
            }
        }
        .sheet(item: $activeSheet) { sheet in
            ProfileSheetManager(sheet: sheet,
                                viewModel: viewModel,
                                songRatings: $songRatings,
                                albumRatings: $albumRatings,
                                artistRatings: $artistRatings,
                                selectedSong: $selectedSong,
                                selectedAlbum: $selectedAlbum,
                                selectedArtist: $selectedArtist)
                .environmentObject(authViewModel)
        }
        // Present separate review feeds
        .fullScreenCover(isPresented: $showSongReviews) {
            ReviewsFeedView(
                filter: .songs,
                displayMode: .reel,
                startingItem: startingSong
            )
        }
        .fullScreenCover(isPresented: $showAlbumReviews) {
            ReviewsFeedView(
                filter: .albums,
                displayMode: .reel,
                startingItem: startingAlbum
            )
        }
        .fullScreenCover(isPresented: $showArtistReviews) {
            ReviewsFeedView(
                filter: .artists,
                displayMode: .reel,
                startingItem: startingArtist
            )
        }
    }

}

// MARK: - ProfileView Extension
private extension ProfileView {
    var isCurrentUser: Bool {
        return authViewModel.user?.id == viewModel.user?.id
    }
    
    func loadAllRatings() async {
        await loadSongRatings()
        await loadAlbumRatings()
        await loadArtistRatings()
    }
    
    func loadSongRatings() async {
        var ratings: [UUID: Int] = [:]
        
        for song in viewModel.favoriteSongs {
            do {
                if let rating = try await viewModel.getSongRating(song) {
                    ratings[song.id] = rating
                }
            } catch {
                // Handle error silently, continue with other songs
                continue
            }
        }
        
        await MainActor.run {
            self.songRatings = ratings
        }
    }
    
    func loadAlbumRatings() async {
        var ratings: [String: Int] = [:]
        
        for album in viewModel.favoriteAlbums {
            do {
                if let rating = try await viewModel.getAlbumRating(album) {
                    ratings[album.id.uuidString] = rating
                }
            } catch {
                // Handle error silently, continue with other albums
                continue
            }
        }
        
        await MainActor.run {
            self.albumRatings = ratings
        }
    }
    
    func loadArtistRatings() async {
        var ratings: [String: Int] = [:]
        
        for artist in viewModel.favoriteArtists {
            do {
                if let rating = try await viewModel.getArtistRating(artist) {
                    ratings[artist] = rating
                }
            } catch {
                // Handle error silently, continue with other artists
                continue
            }
        }
        
        await MainActor.run {
            self.artistRatings = ratings
        }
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

#Preview {
    ProfileView()
        .environmentObject(AuthViewModel())
        .environmentObject(MusicPlatformAuthViewModel())
} 
