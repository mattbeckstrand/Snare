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
    @State private var showMediaDetail = false
    @State private var selectedMediaDetail: MediaDetailView.MediaType?
    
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
        .sheet(item: $selectedSong) { song in
            NavigationView {
                MediaDetailView(
                    mediaType: .song(song),
                    isOwner: true,
                    userFavorite: nil,
                    onDelete: {
                        handleMediaDelete(mediaType: .song(song))
                    },
                    onDone: {
                        selectedSong = nil
                    },
                    onUpdate: {
                        Task {
                            await viewModel.fetchFavorites()
                        }
                    }
                )
                .environmentObject(authViewModel)
            }
        }
        .sheet(item: $selectedArtist) { artist in
            NavigationView {
                MediaDetailView(
                    mediaType: .artist(artist),
                    isOwner: true,
                    userFavorite: nil,
                    onDelete: {
                        handleMediaDelete(mediaType: .artist(artist))
                    },
                    onDone: {
                        selectedArtist = nil
                    },
                    onUpdate: {
                        Task {
                            await viewModel.fetchFavorites()
                        }
                    }
                )
                .environmentObject(authViewModel)
            }
        }
        .fullScreenCover(isPresented: $showSongReviews) {
            let reviews = viewModel.favoriteSongs
            let initialIndex = startingSong.flatMap { song in reviews.firstIndex(where: { $0.id == song.id }) } ?? 0
            SimpleReviewFeed.userSongReviews(
                userId: authViewModel.user?.id ?? "",
                title: "My Song Reviews",
                onReviewTapped: { review, profile in handleReviewTap(review: review) },
                initialIndex: initialIndex
            )
        }
        .fullScreenCover(isPresented: $showAlbumReviews) {
            let reviews = viewModel.favoriteAlbums
            let initialIndex = startingAlbum.flatMap { album in reviews.firstIndex(where: { $0.id == album.id }) } ?? 0
            SimpleReviewFeed.userAlbumReviews(
                userId: authViewModel.user?.id ?? "",
                title: "My Album Reviews",
                onReviewTapped: { review, profile in handleReviewTap(review: review) },
                initialIndex: initialIndex
            )
        }
        .fullScreenCover(isPresented: $showArtistReviews) {
            let reviews = viewModel.favoriteArtists
            let initialIndex = startingArtist.flatMap { artist in reviews.firstIndex(where: { $0 == artist }) } ?? 0
            SimpleReviewFeed.userArtistReviews(
                userId: authViewModel.user?.id ?? "",
                title: "My Artist Reviews",
                onReviewTapped: { review, profile in handleReviewTap(review: review) },
                initialIndex: initialIndex
            )
        }
        .sheet(isPresented: $showMediaDetail) {
            if let mediaType = selectedMediaDetail {
                NavigationView {
                    MediaDetailView(
                        mediaType: mediaType,
                        isOwner: true,
                        userFavorite: nil,
                        onDelete: {
                            // Handle delete based on media type
                            handleMediaDelete(mediaType: mediaType)
                        },
                        onUpdate: {
                            // Refresh the review feed
                            Task {
                                await viewModel.fetchFavorites()
                            }
                        }
                    )
                    .environmentObject(authViewModel)
                }
            }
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
            if let rating = await UnifiedReviewService.shared.getRating(for: song) {
                ratings[song.id] = rating
            }
        }
        
        await MainActor.run {
            self.songRatings = ratings
        }
    }
    
    func loadAlbumRatings() async {
        var ratings: [String: Int] = [:]
        
        for album in viewModel.favoriteAlbums {
            if let rating = await UnifiedReviewService.shared.getRating(for: album) {
                ratings[album.id.uuidString] = rating
            }
        }
        
        await MainActor.run {
            self.albumRatings = ratings
        }
    }
    
    func loadArtistRatings() async {
        var ratings: [String: Int] = [:]
        
        for artist in viewModel.favoriteArtists {
            if let rating = await UnifiedReviewService.shared.getRating(for: artist) {
                ratings[artist] = rating
            }
        }
        
        await MainActor.run {
            self.artistRatings = ratings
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
    func addAlbumToFavorites(_ album: Album) {
        Task {
            await viewModel.addFavoriteAlbum(album)
        }
        viewModel.albumSearchText = ""
        viewModel.debouncedAlbumResults = []
    }
    
    func addArtistToFavorites(_ artist: String) {
        Task {
            await viewModel.addFavoriteArtist(artist)
        }
        viewModel.artistSearchText = ""
        viewModel.debouncedArtistResults = []
    }
    
    // MARK: - Review Feed Navigation
    func handleReviewTap(review: UserFavorite) {
        // Convert UserFavorite to MediaType and show MediaDetailView
        if let mediaType = convertUserFavoriteToMediaType(review) {
            selectedMediaDetail = mediaType
            showMediaDetail = true
        }
    }
    
    func handleMediaDelete(mediaType: MediaDetailView.MediaType) {
        Task {
            switch mediaType {
            case .song(let song):
                await viewModel.removeFavoriteSong(song)
            case .album(let album):
                await viewModel.removeFavoriteAlbum(album)
            case .artist(let artist):
                await viewModel.removeFavoriteArtist(artist)
            }
            showMediaDetail = false
        }
    }
    
    func convertUserFavoriteToMediaType(_ favorite: UserFavorite) -> MediaDetailView.MediaType? {
        switch favorite.itemType {
        case "song":
            if let song = favorite.toSong() {
                return .song(song)
            }
        case "album":
            if let album = favorite.toAlbum() {
                return .album(album)
            }
        case "artist":
            if let artistName = favorite.title {
                return .artist(artistName)
            }
        default:
            break
        }
        return nil
    }
    

}

#Preview {
    ProfileView()
        .environmentObject(AuthViewModel())
        .environmentObject(MusicPlatformAuthViewModel())
} 
