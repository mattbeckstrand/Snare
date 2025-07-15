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
    @State private var showReviewCreation = false
    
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

    // Helper: rolling 30-day listens count - use the same logic as ModernListeningHistoryView
    private var rollingListensCount: Int {
        // Use the total listening history count from the database for accuracy
        // Only return the count if listening history has been loaded
        return viewModel.totalListeningHistoryCount
    }
    // Helper: reviews count - use actual user favorites count
    private var reviewsCount: Int {
        return viewModel.userFavorites.count
    }
    // Helper: followers/following
    private var followersCount: Int { viewModel.followerCount }
    private var followingCount: Int { viewModel.followingCount }
    
    // Helper: tab number - only show numbers when data is loaded
    private func tabNumber(for tab: ProfileTab) -> String {
        // Don't show numbers until data is properly loaded
        if viewModel.isLoading || (viewModel.user == nil && viewModel.listeningHistory.isEmpty) {
            return "—"
        }
        
        switch tab {
        case .listens:
            // Only show listens count if listening history has been loaded
            if viewModel.listeningHistory.isEmpty && viewModel.totalListeningHistoryCount == 0 {
                return "—"
            }
            return "\(rollingListensCount)"
        case .reviews:
            return "\(reviewsCount)"
        case .followers:
            return "\(followersCount)"
        case .following:
            return "\(followingCount)"
        }
    }
    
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
                // Vibrant blue gradient background
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color(hex: "#007AFF").opacity(0.05),
                        Color(hex: "#FFFFFF")
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Header with notification and settings buttons
                    HStack {
                        Spacer()
                        HStack(spacing: 16) {
                            Button(action: {
                                // TODO: Implement notifications
                            }) {
                                Image(systemName: "bell.fill")
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundColor(Color(hex: "#007AFF"))
                                    .frame(width: 44, height: 44)
                                    .background(
                                        Circle()
                                            .fill(Color(hex: "#007AFF").opacity(0.1))
                                    )
                            }
                            
                            Button(action: {
                                activeSheet = .editProfile
                            }) {
                                Image(systemName: "gearshape.fill")
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundColor(Color(hex: "#007AFF"))
                                    .frame(width: 44, height: 44)
                                    .background(
                                        Circle()
                                            .fill(Color(hex: "#007AFF").opacity(0.1))
                                    )
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                    }
                    
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            // Clean profile header
                            ProfileHeaderView(
                                viewModel: viewModel,
                                activeSheet: $activeSheet
                            )

                            Spacer().frame(height: 16)

                            // Add Review button (only show when reviews tab is selected) - positioned above stats banner
                            if selectedProfileTab == .reviews {
                                HStack {
                                    Spacer()
                                    Button(action: { showReviewCreation.toggle() }) {
                                        HStack(spacing: 6) {
                                            Image(systemName: showReviewCreation ? "minus" : "plus")
                                                .font(.system(size: 14, weight: .semibold))
                                            Text(showReviewCreation ? "Cancel" : "Add Review")
                                                .font(.system(size: 14, weight: .semibold))
                                        }
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 20)
                                                .fill(Color(hex: "#007AFF"))
                                        )
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.bottom, 8)
                            }

                            // Interactive stats tab bar with numbers
                            HStack(spacing: 0) {
                                ForEach(ProfileTab.allCases, id: \.self) { tab in
                                    Button(action: { 
                                        selectedProfileTab = tab
                                        if tab == .followers {
                                            activeSheet = .followers
                                        } else if tab == .following {
                                            activeSheet = .following
                                        }
                                    }) {
                                        VStack(spacing: 4) {
                                            // Show number above label
                                            Text(tabNumber(for: tab))
                                                .font(.system(size: 20, weight: .bold))
                                                .foregroundColor(selectedProfileTab == tab ? Color(hex: "#007AFF") : Color(hex: "#8E8E93"))
                                            Text(tab.rawValue)
                                                .font(.system(size: 14, weight: selectedProfileTab == tab ? .semibold : .medium))
                                                .foregroundColor(selectedProfileTab == tab ? Color(hex: "#007AFF") : Color(hex: "#8E8E93"))
                                            if selectedProfileTab == tab {
                                                Rectangle()
                                                    .fill(Color(hex: "#007AFF"))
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
                            .background(
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(Color.white)
                                    .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 2)
                            )
                            .padding(.horizontal, 16)

                            // Main content for selected tab
                            Group {
                                if selectedProfileTab == .listens {
                                    ListensWrappedView(viewModel: viewModel)
                                        .padding(.top, 16)
                                } else if selectedProfileTab == .reviews {
                                    UnifiedReviewsView(
                                        viewModel: viewModel,
                                        showReviewCreation: $showReviewCreation
                                    )
                                } else if selectedProfileTab == .followers {
                                    // This will be handled by the sheet
                                    EmptyView()
                                } else if selectedProfileTab == .following {
                                    // This will be handled by the sheet
                                    EmptyView()
                                }
                            }
                        }
                    }
                    .refreshable {
                        Task {
                            await SyncManager.shared.quickSync()
                            // Force refresh all data
                            await viewModel.forceRefreshAll()
                            await viewModel.fetchUserFavorites()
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
                await viewModel.fetchUserFavorites()
                await viewModel.fetchFollowerInfo()
                await viewModel.fetchListeningHistory()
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



// MARK: - Helper Functions
private func extractArtworkUrlFromMetadata(_ metadata: String?) -> String {
    guard let metadataString = metadata,
          let metadataData = metadataString.data(using: .utf8),
          let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] else {
        return ""
    }
    return metadata["artworkUrl"] as? String ?? metadata["albumArtUrl"] as? String ?? ""
}

private func extractAlbumArtUrlFromMetadata(_ metadata: String?, itemType: String) -> String? {
    guard let metadataString = metadata,
          let metadataData = metadataString.data(using: .utf8),
          let json = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] else {
        return nil
    }
    
    if itemType == "song" {
        return json["albumArtUrl"] as? String
    } else if itemType == "album" {
        return json["albumArtUrl"] as? String ?? json["artworkUrl"] as? String
    }
    return nil
}

// MARK: - Unified Reviews View
struct UnifiedReviewsView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Binding var showReviewCreation: Bool
    
    @State private var showMediaDetail = false
    @State private var selectedMediaDetail: MediaDetailView.MediaType?
    @State private var selectedSongForDetail: Song? = nil
    @State private var pendingSongForDetail: Song? = nil
    @State private var searchText = ""
    @State private var searchResults: [ReviewCreationModal.SearchResult] = []
    @State private var selectedItem: ReviewCreationModal.SearchResult?
    @State private var showReviewModal = false
    
    private var combinedReviews: [UserFavorite] {
        return viewModel.userFavorites
    }
    
    var body: some View {
        VStack(spacing: showReviewCreation ? 20 : 0) {

            
            // Search bar (shown when adding review)
            if showReviewCreation {
                VStack(spacing: 12) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        
                        TextField("Search for songs or albums...", text: $searchText)
                            .textFieldStyle(PlainTextFieldStyle())
                        
                        if !searchText.isEmpty {
                            Button(action: { searchText = "" }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.systemGray6))
                    )
                    .padding(.horizontal, 20)
                    
                    // Search results
                    if !searchText.isEmpty && !searchResults.isEmpty {
                        ScrollView {
                            LazyVStack(spacing: 8) {
                                ForEach(searchResults, id: \.id) { result in
                                    ProfileSearchResultRow(
                                        result: result,
                                        isSelected: selectedItem?.id == result.id
                                    ) {
                                        selectedItem = result
                                        searchText = result.title
                                        // Immediately show the modal after selection
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                            showReviewModal = true
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                        .frame(maxHeight: 200)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            
            if combinedReviews.isEmpty {
                EmptyReviewsView()
            } else {
                // Grid Layout for Reviews (3 columns Instagram style)
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 0),
                    GridItem(.flexible(), spacing: 0),
                    GridItem(.flexible(), spacing: 0)
                ], spacing: 0) {
                    ForEach(combinedReviews) { review in
                        ReviewGridCard(review: review)
                            .onTapGesture {
                                handleReviewTap(review)
                            }
                    }
                }
            }
        }
        .onChange(of: searchText) { newValue in
            performSearch(query: newValue)
        }
        .sheet(isPresented: $showReviewModal) {
            if let item = selectedItem {
                Group {
                    switch item {
                    case .song(let song):
                        UnifiedReviewView.create(
                            for: song,
                            isPresented: $showReviewModal,
                            onSuccess: {
                                Task {
                                    await viewModel.fetchUserFavorites()
                                }
                                // Clear selection after successful submission
                                selectedItem = nil
                                searchText = ""
                                // Explicitly close the modal
                                showReviewModal = false
                            }
                        )
                    case .album(let album):
                        UnifiedReviewView.create(
                            for: album,
                            isPresented: $showReviewModal,
                            onSuccess: {
                                Task {
                                    await viewModel.fetchUserFavorites()
                                }
                                // Clear selection after successful submission
                                selectedItem = nil
                                searchText = ""
                                // Explicitly close the modal
                                showReviewModal = false
                            }
                        )
                    case .artist(let artist):
                        UnifiedReviewView.create(
                            for: artist,
                            isPresented: $showReviewModal,
                            onSuccess: {
                                Task {
                                    await viewModel.fetchUserFavorites()
                                }
                                // Clear selection after successful submission
                                selectedItem = nil
                                searchText = ""
                                // Explicitly close the modal
                                showReviewModal = false
                            }
                        )
                    }
                }
            }
        }
        .sheet(isPresented: $showMediaDetail) {
            if let mediaType = selectedMediaDetail {
                MediaDetailView(
                    mediaType: mediaType,
                    isOwner: true,
                    userFavorite: nil,
                    onDelete: {
                        // Handle delete based on media type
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
                )
            }
        }
        .sheet(item: $selectedSongForDetail) { song in
            NewSongDetailView(song: song)
        }
    }
    
    private func handleReviewTap(_ review: UserFavorite) {
        // Parse metadata to get artwork URL
        var albumArtUrl = ""
        if let metadataString = review.itemMetadata,
           let metadataData = metadataString.data(using: .utf8),
           let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] {
            albumArtUrl = metadata["artworkUrl"] as? String ?? metadata["albumArtUrl"] as? String ?? ""
        }
        
        // Create a Song object for navigation
        let song = Song(
            id: UUID(),
            title: review.title ?? "Unknown",
            artist: review.artist ?? "Unknown Artist",
            album: review.album ?? "Unknown Album",
            albumArtUrl: albumArtUrl,
            duration: 0,
            genre: nil,
            releaseDate: nil,
            createdAt: review.createdAt,
            spotifyId: nil,
            appleMusicId: nil,
            previewUrl: nil,
            externalUrls: nil,
            playedAt: nil,
            isrc: nil
        )
        selectedSongForDetail = song
    }
    
    private func performSearch(query: String) {
        guard !query.isEmpty else {
            searchResults = []
            return
        }
        
        Task {
            do {
                async let songsTask = viewModel.searchSongs(query: query)
                async let albumsTask = viewModel.searchAlbums(query: query)
                
                let (songs, albums) = try await (songsTask, albumsTask)
                
                await MainActor.run {
                    var results: [ReviewCreationModal.SearchResult] = []
                    
                    // Add songs (limit to 5)
                    results.append(contentsOf: songs.prefix(5).map { ReviewCreationModal.SearchResult.song($0) })
                    
                    // Add albums (limit to 5)
                    results.append(contentsOf: albums.prefix(5).map { ReviewCreationModal.SearchResult.album($0) })
                    
                    self.searchResults = results
                }
            } catch {
                print("Search error: \(error)")
                await MainActor.run {
                    self.searchResults = []
                }
            }
        }
    }
}

struct ReviewGridCard: View {
    let review: UserFavorite
    
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            artworkSection
            contentSection
        }
    }
    
    private var artworkSection: some View {
        let artworkUrl = extractArtworkUrlFromMetadata(review.itemMetadata)
        
        return ZStack(alignment: .topTrailing) {
            // Main artwork
            Group {
                if !artworkUrl.isEmpty {
                    AsyncImage(url: URL(string: artworkUrl)) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color(.systemGray5))
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 16))
                                    .foregroundColor(.secondary)
                            )
                    }
                    .aspectRatio(1, contentMode: .fill)
                    .clipped()
                } else {
                    Rectangle()
                        .fill(Color(.systemGray5))
                        .aspectRatio(1, contentMode: .fill)
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                        )
                }
            }
            
            // Star rating in top-right corner - pill-shaped badge
            if let rating = review.rating, rating > 0 {
                HStack(spacing: 3) {
                    Text("\(Int(round(rating)))")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                    Image(systemName: "star.fill")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: "#FFD700"))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(Color.black.opacity(0.5))
                        .shadow(color: .black.opacity(0.2), radius: 2, x: 0, y: 1)
                )
                .padding(.top, 8)
                .padding(.trailing, 8)
            }
        }
    }
    
    private var contentSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            
            // Title and Artist at bottom - enhanced text visibility
            VStack(alignment: .leading, spacing: 2) {
                Text(review.title ?? "Unknown")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.8), radius: 4, x: 0, y: 2)
                    .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
                
                Text(review.artist ?? "Unknown Artist")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.8), radius: 4, x: 0, y: 2)
                    .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}

struct EmptyReviewsView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "star.circle")
                .font(.system(size: 48, weight: .light))
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text("No Reviews Yet")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("Start reviewing your favorite music to see them here")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

// MARK: - Review Card Component
struct ReviewCard: View {
    let review: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 12) {
                // Album Art
                let albumArtUrl = extractAlbumArtUrlFromMetadata(review.itemMetadata, itemType: review.itemType)
                AsyncImage(url: URL(string: albumArtUrl ?? "")) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color(hex: "#F2F2F7"))
                        .overlay(
                            Image(systemName: review.itemType == "song" ? "music.note" : "square.stack")
                                .font(.system(size: 24))
                                .foregroundColor(Color(hex: "#8E8E93"))
                        )
                }
                .frame(width: .infinity, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                // Title and Artist
                VStack(alignment: .leading, spacing: 4) {
                    Text(review.title ?? "Unknown")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color(hex: "#007AFF"))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    
                    Text(review.artist ?? "Unknown Artist")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    // Type indicator
                    HStack {
                        Image(systemName: review.itemType == "song" ? "music.note" : "square.stack")
                            .font(.system(size: 12))
                            .foregroundColor(Color(hex: "#007AFF"))
                        Text(review.itemType == "song" ? "Song" : "Album")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color(hex: "#007AFF"))
                        Spacer()
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Profile Search Result Row
struct ProfileSearchResultRow: View {
    let result: ReviewCreationModal.SearchResult
    let isSelected: Bool
    let onTap: () -> Void
    
    @State private var isPressed = false
    
    var body: some View {
        Button(action: {
            isPressed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                onTap()
                isPressed = false
            }
        }) {
            HStack(spacing: 12) {
                // Artwork
                AsyncImage(url: URL(string: result.artworkUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: iconName)
                                .font(.system(size: 20))
                                .foregroundColor(.gray)
                        )
                }
                .frame(width: 50, height: 50)
                .cornerRadius(8)
                
                // Content info
                VStack(alignment: .leading, spacing: 2) {
                    Text(result.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(result.subtitle)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                Spacer()
                
                // Selection indicator
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.green)
                } else {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 20))
                        .foregroundColor(.blue)
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected ? Color.green.opacity(0.1) : Color.clear)
            )
        }
        .scaleEffect(isPressed ? 0.95 : 1.0)
        .animation(.easeInOut(duration: 0.1), value: isPressed)
        .buttonStyle(PlainButtonStyle())
    }
    
    private var iconName: String {
        switch result {
        case .song: return "music.note"
        case .album: return "opticaldisc"
        case .artist: return "person.fill"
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
