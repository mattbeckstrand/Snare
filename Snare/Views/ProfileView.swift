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
    @ObservedObject var homeViewModel: HomeViewModel
    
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
    @State private var selectedSongForDetail: Song? = nil
    @State private var pendingSongForDetail: Song? = nil
    
    // Ratings state for the favorite views
    @State private var songRatings: [UUID: Double] = [:]
    @State private var albumRatings: [String: Double] = [:]
    @State private var artistRatings: [String: Double] = [:]

    // New: Interactive stats tab
    enum ProfileTab: String, CaseIterable {
        case listens = "Listens"
        case reviews = "Reviews"
        case followers = "Followers"
        case following = "Following"
    }
    @State private var selectedProfileTab: ProfileTab = .listens

    // Helper: rolling 14-day listens count
    private var rollingListensCount: Int {
        let calendar = Calendar.current
        let now = Date()
        guard let twoWeeksAgo = calendar.date(byAdding: .day, value: -14, to: now) else { return 0 }
        return viewModel.listeningHistory.filter { $0.timestamp >= twoWeeksAgo }.count
    }
    // Helper: reviews count
    private var reviewsCount: Int {
        viewModel.favoriteSongs.count + viewModel.favoriteAlbums.count + viewModel.favoriteArtists.count
    }
    // Helper: followers/following
    private var followersCount: Int { viewModel.followerCount }
    private var followingCount: Int { viewModel.followingCount }
    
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
                Color(.systemBackground).ignoresSafeArea()
                VStack(spacing: 0) {
                    // Color scheme toggle
                    Picker("Appearance", selection: $viewModel.colorSchemePreference) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .padding([.top, .horizontal])
                    
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            // Clean profile header
                            ProfileHeaderView(
                                viewModel: viewModel,
                                activeSheet: $activeSheet
                            )

                            Spacer().frame(height: 8)

                            // Interactive stats tab bar with numbers
                            HStack(spacing: 0) {
                                ForEach(ProfileTab.allCases, id: \.self) { tab in
                                    Button(action: { selectedProfileTab = tab }) {
                                        VStack(spacing: 2) {
                                            // Show number above label
                                            Text(tab == .listens ? "\(rollingListensCount)" :
                                                 tab == .reviews ? "\(reviewsCount)" :
                                                 tab == .followers ? "\(followersCount)" :
                                                 tab == .following ? "\(followingCount)" : "")
                                                .font(.system(size: 18, weight: .bold))
                                                .foregroundColor(selectedProfileTab == tab ? Color(hex: "#134074") : Color(hex: "#8DA9C4"))
                                            Text(tab.rawValue)
                                                .font(.system(size: 16, weight: selectedProfileTab == tab ? .bold : .regular))
                                                .foregroundColor(selectedProfileTab == tab ? Color(hex: "#134074") : Color(hex: "#8DA9C4"))
                                            if selectedProfileTab == tab {
                                                Rectangle()
                                                    .fill(Color(hex: "#134074"))
                                                    .frame(height: 3)
                                                    .cornerRadius(2)
                                            } else {
                                                Rectangle()
                                                    .fill(Color.clear)
                                                    .frame(height: 3)
                                            }
                                        }
                                        .frame(maxWidth: .infinity)
                                    }
                                }
                            }
                            .padding(.top, 8)
                            .padding(.horizontal, 8)

                            // Main content for selected tab
                            Group {
                                if selectedProfileTab == .listens {
                                    ListensWrappedView(viewModel: viewModel)
                                } else if selectedProfileTab == .reviews {
                                    // Placeholder for reviews tab
                                    Text("Reviews coming soon...")
                                        .padding()
                                } else if selectedProfileTab == .followers {
                                    // Placeholder for followers tab
                                    Text("Followers coming soon...")
                                        .padding()
                                } else if selectedProfileTab == .following {
                                    // Placeholder for following tab
                                    Text("Following coming soon...")
                                        .padding()
                                }
                            }
                            .padding(.top, 16)
                        }
                    }
                    .refreshable {
                        Task {
                            await SyncManager.shared.quickSync()
                            // Force refresh all data
                            await viewModel.forceRefreshAll()
                            await loadAllRatings()
                        }
                    }
                    .padding(.vertical)
                }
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
        .fullScreenCover(isPresented: $showSongReviews, onDismiss: {
            if let song = pendingSongForDetail {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    selectedSongForDetail = song
                    pendingSongForDetail = nil
                }
            }
            startingSong = nil
        }) {
            NavigationView {
                if let song = startingSong {
                    SimpleReviewFeed.userSongReviews(
                        userId: authViewModel.user?.id ?? "",
                        startingWith: song,
                        title: "My Song Reviews",
                        onReviewTapped: { review, profile in handleReviewTap(review: review) },
                        onAlbumArtTapped: { favorite in
                            if favorite.itemType == "song", let song = favorite.toSong() {
                                pendingSongForDetail = song
                                showSongReviews = false
                            }
                        }
                    )
                } else {
                    SimpleReviewFeed.userSongReviews(
                        userId: authViewModel.user?.id ?? "",
                        title: "My Song Reviews",
                        onReviewTapped: { review, profile in handleReviewTap(review: review) },
                        onAlbumArtTapped: { favorite in
                            if favorite.itemType == "song", let song = favorite.toSong() {
                                pendingSongForDetail = song
                                showSongReviews = false
                            }
                        }
                    )
                }
            }
        }
        .fullScreenCover(isPresented: $showAlbumReviews, onDismiss: {
            if let song = pendingSongForDetail {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    selectedSongForDetail = song
                    pendingSongForDetail = nil
                }
            }
            startingAlbum = nil
        }) {
            NavigationView {
                if let album = startingAlbum {
                    SimpleReviewFeed.userAlbumReviews(
                        userId: authViewModel.user?.id ?? "",
                        startingWith: album,
                        title: "My Album Reviews",
                        onReviewTapped: { review, profile in handleReviewTap(review: review) },
                        onAlbumArtTapped: { favorite in
                            if favorite.itemType == "song", let song = favorite.toSong() {
                                pendingSongForDetail = song
                                showAlbumReviews = false
                            }
                        }
                    )
                } else {
                    SimpleReviewFeed.userAlbumReviews(
                        userId: authViewModel.user?.id ?? "",
                        title: "My Album Reviews",
                        onReviewTapped: { review, profile in handleReviewTap(review: review) },
                        onAlbumArtTapped: { favorite in
                            if favorite.itemType == "song", let song = favorite.toSong() {
                                pendingSongForDetail = song
                                showAlbumReviews = false
                            }
                        }
                    )
                }
            }
        }
        .fullScreenCover(isPresented: $showArtistReviews, onDismiss: {
            if let song = pendingSongForDetail {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    selectedSongForDetail = song
                    pendingSongForDetail = nil
                }
            }
            startingArtist = nil
        }) {
            NavigationView {
                if let artist = startingArtist {
                    SimpleReviewFeed.userArtistReviews(
                        userId: authViewModel.user?.id ?? "",
                        startingWith: artist,
                        title: "My Artist Reviews",
                        onReviewTapped: { review, profile in handleReviewTap(review: review) },
                        onAlbumArtTapped: { favorite in
                            if favorite.itemType == "song", let song = favorite.toSong() {
                                pendingSongForDetail = song
                                showArtistReviews = false
                            }
                        }
                    )
                } else {
                    SimpleReviewFeed.userArtistReviews(
                        userId: authViewModel.user?.id ?? "",
                        title: "My Artist Reviews",
                        onReviewTapped: { review, profile in handleReviewTap(review: review) },
                        onAlbumArtTapped: { favorite in
                            if favorite.itemType == "song", let song = favorite.toSong() {
                                pendingSongForDetail = song
                                showArtistReviews = false
                            }
                        }
                    )
                }
            }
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
        var ratings: [UUID: Double] = [:]
        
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
        var ratings: [String: Double] = [:]
        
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
        var ratings: [String: Double] = [:]
        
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
    ProfileView(homeViewModel: HomeViewModel())
        .environmentObject(AuthViewModel())
        .environmentObject(MusicPlatformAuthViewModel())
} 
