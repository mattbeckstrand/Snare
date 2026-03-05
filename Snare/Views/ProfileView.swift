import SwiftUI
import Combine
import Foundation
import PhotosUI

#if canImport(UIKit)
import UIKit
#endif

struct ProfileView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var musicPlatformAuthViewModel: MusicPlatformAuthViewModel
    @ObservedObject var viewModel = ProfileViewModel.shared
    @ObservedObject var homeViewModel: HomeViewModel
    @StateObject var notificationService = NotificationService.shared

    // State for showing various sheets
    @State var activeSheet: ActiveSheet?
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
    @State var showReviewCreation = false
    @State var showRepliesSearch = false
    @State var repliesSearchText = ""

    // Selected review to display in ReviewDetailView
    @State var selectedReviewForDetail: UserFavorite? = nil

    // Selected discovery to display in DiscoveryDetailView
    @State var activeDiscoveryForDetail: Discovery? = nil

    // Replies tab navigation state (separate from DeepLinkService to avoid conflicts)
    @State var repliesNavigationState: RepliesNavigationState? = nil

    @State var showPlaylistSelector = false

    // Followers/Following navigation state
    @State var showFollowers = false
    @State var showFollowing = false

    // Ratings state for the favorite views
    @State private var songRatings: [UUID: Double] = [:]
    @State private var albumRatings: [String: Double] = [:]
    @State private var artistRatings: [String: Double] = [:]

    // Cache tab numbers to prevent bouncing
    @State var cachedTabNumbers: [ProfileTab: String] = [:]
    @StateObject private var router = SnareRouter()

    // New: Interactive stats tab
    enum ProfileTab: String, CaseIterable {
        case listens = "Listens"
        case reviews = "Reviews"
        case playlists = "Playlists"
        case replies = "Replies"
    }
    
    // Computed property to filter available tabs based on listening history availability
    var availableTabs: [ProfileTab] {
        // Consider listening history "loaded" if any of these are true:
        // - cached summary has listens > 0
        // - viewModel summaryListensCount > 0
        // - totalListeningHistoryCount > 0
        // - listeningHistory array non-empty
        let summary = getCachedProfileSummary()
        let hasListeningHistory =
            (summary?.listens ?? 0) > 0 ||
            viewModel.summaryListensCount > 0 ||
            viewModel.totalListeningHistoryCount > 0 ||
            !viewModel.listeningHistory.isEmpty
        // 3 tabs when no history (Reviews, Playlists, Replies); 4 when history exists
        return hasListeningHistory ? ProfileTab.allCases : [.reviews, .playlists, .replies]
    }
    
    @State var selectedProfileTab: ProfileTab = .reviews
    @State private var hasInitializedTabs = false

    // MARK: - ActiveSheet Enum
    enum ActiveSheet: Identifiable {
        case musicHistory, editProfile, followRequests
        case favoriteSongs, favoriteAlbums, favoriteArtists, recentlyPlayed
        
        var id: Self { self }
    }
    
    // (RepliesNavigationState moved to Views/Profile/RepliesView.swift)
    
    // Extracted to ProfileComponents/ProfileHelpers.swift:
    // rollingListensCount, reviewsCount, tabNumber, calculateTabNumber,
    // getConnectedPlatforms, platformLogo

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
    
    // MARK: - Computed Properties
    // Extracted to ProfileComponents/:
    // ProfileHeaderButtons.swift — headerButtons
    // ProfileContextButtons.swift — contextButtons, followersFollowingCounts, connectedPlatforms, all *ContextButtons
    // ProfileTabBar.swift — tabBar, tabButton, repliesSearchBar, mainContent, navigateToNextTab/Previous
    // ProfileHelpers.swift — getConnectedPlatforms, platformLogo, rollingListensCount, reviewsCount, tabNumber, calculateTabNumber

    private var scrollContent: some View {
        LazyVStack(spacing: 0) {
            // Clean profile header
            ProfileHeaderView(
                viewModel: viewModel,
                activeSheet: $activeSheet
            )

            Spacer().frame(height: 12)

            // Context buttons based on selected tab
            contextButtons

            // Interactive stats tab bar with numbers
            tabBar

            // Search bar for replies
            repliesSearchBar

            // Main content for selected tab
            mainContent
        }
    }
    
    private var mainScrollView: some View {
        ScrollView {
            scrollContent
        }
        .background(Color.clear) // Prevent gray overlay during refresh
        .refreshable {
            Task {
                // Clear tab number cache to ensure fresh numbers are displayed
                clearTabNumberCache()
                
                await SyncManager.shared.quickSync()
                // Force refresh all data
                await viewModel.forceRefreshAll()
                await viewModel.fetchUserFavorites()
                await viewModel.fetchReplyCount()
                await viewModel.syncPlaylistsToDatabase()
                await loadAllRatings()
            }
        }
        .padding(.bottom, 20)
    }
    
    private var mainVStack: some View {
        VStack(spacing: 0) {
            // Header with notification and settings buttons - aligned with profile pic
            headerButtons
            
            mainScrollView
        }
    }
    
    private var mainZStack: some View {
        ZStack {
            // Dynamic background
            AppColors.background
                .ignoresSafeArea()
            
            mainVStack
        }
        .navigationBarHidden(true)
        .padding(.top, -16) // Move content up more significantly
    }
    
    private var mainNavigationView: some View {
        NavigationStack(path: $router.path) {
            mainZStack
                .navigationDestination(for: SnareDestination.self) { destination in
                    SnareDestinationResolver(destination: destination)
                        .environmentObject(authViewModel)
                }
        }
    }
    
    private var onAppearModifier: some View {
        mainNavigationView
            .onAppear {
                Task {

                    
                    // Clear any stale deep link state to prevent random reviews from appearing
                    DeepLinkService.shared.clearPendingNavigation()
                    
                    // Mark current user's profile as viewed for new music indicator
                    if let currentUserId = authViewModel.user?.id {
                        NewMusicIndicatorService.shared.markProfileAsViewed(for: currentUserId)
                    }
                    
                    // Only perform a full fetch if we don't already have profile data
                    if viewModel.user == nil {

                        await viewModel.fetchData()
                    } else {

                        // Perform a lightweight background refresh without clearing UI
                        await viewModel.refreshBackground()
                    }

                    await loadAllRatings()
                    // Fetch notifications for badge count
                    await notificationService.fetchNotifications()
                    // Light sync to keep data fresh (guarded inside SyncManager)
                    if SyncManager.shared.needsSync {
                        await SyncManager.shared.quickSync()
                    }
                    
                    // Clear tab number cache to ensure fresh numbers are displayed
                    clearTabNumberCache()


                    
                    // Only adjust selected tab once during initialization to prevent glitching
                    if !hasInitializedTabs {
                        // Initialize tabs only once
                        if !availableTabs.contains(selectedProfileTab) {

                            selectedProfileTab = availableTabs.first ?? .reviews
                        }
                        hasInitializedTabs = true

                    }
                    

                }
            }
    }
    
    private var sheetModifiers: some View {
        onAppearModifier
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
            .sheet(isPresented: $showPlaylistSelector) {
                PlaylistSelectorSheet(
                    allPlaylists: viewModel.playlists,
                    selectedIds: Set(UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds") ?? []),
                    onDone: { newSelection in
                        UserDefaults.standard.set(Array(newSelection), forKey: "selectedPlaylistIds")
                        // Post notification to refresh playlists view
                        NotificationCenter.default.post(name: NSNotification.Name("PlaylistsUpdated"), object: nil)
                        
                        // Sync to database for friends to see
                        Task {
                            if let userId = AuthService.shared.session?.user.id {
                                do {
                                    try await UserPlaylistService.shared.syncUserPlaylistsFromUserDefaults(for: userId.uuidString)
                                } catch {
                                }
                            }
                        }
                        
                        showPlaylistSelector = false
                    },
                    onCancel: { showPlaylistSelector = false }
                )
            }
    }
    
    private var onChangeModifiers: some View {
        sheetModifiers
            .onChange(of: showPlaylistSelector) { _, isPresented in
                // When playlist selector is dismissed, refresh the view model to update playlists
                if !isPresented {
                    Task {
                        await viewModel.fetchPlaylists()
                    }
                }
            }
    }
    
    private var fullScreenCoverModifiers: some View {
        onChangeModifiers
            .fullScreenCover(isPresented: $showSongReviews, onDismiss: {
                if let song = pendingSongForDetail {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        selectedSongForDetail = song
                        pendingSongForDetail = nil
                    }
                }
                startingSong = nil
            }) {
                NavigationStack {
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
                NavigationStack {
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
                NavigationStack {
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
    }
    
    private var mediaDetailSheet: some View {
        fullScreenCoverModifiers
            .sheet(isPresented: $showMediaDetail) {
                if let mediaType = selectedMediaDetail {
                    NavigationStack {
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
    
    private var navigationLinkBackground: some View {
        mediaDetailSheet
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
    
    private var reviewDetailFullScreenCover: some View {
        navigationLinkBackground
            // Present full-screen ReviewDetailView when a review card is tapped
            .fullScreenCover(item: $selectedReviewForDetail) { review in
                NavigationStack {
                    ReviewDetailView(favorite: review, profile: review.user, targetCommentId: nil)
                        .environmentObject(authViewModel)
                }
            }
            // Present full-screen DiscoveryDetailView when a discovery card is tapped
            .fullScreenCover(item: $activeDiscoveryForDetail) { discovery in
                NavigationStack {
                    DiscoveryDetailView(discovery: discovery, profile: discovery.user, targetCommentId: nil)
                        .environmentObject(authViewModel)
                }
            }
            // Present FollowListView for followers/following
            .fullScreenCover(isPresented: $showFollowers) {
                FollowListView(profiles: viewModel.followers, listType: .followers)
                    .environmentObject(authViewModel)
            }
            .fullScreenCover(isPresented: $showFollowing) {
                FollowListView(profiles: viewModel.following, listType: .following)
                    .environmentObject(authViewModel)
            }
            // Removed deep link listeners to prevent conflicts with ContentView navigation
            // Handle replies tab navigation state
            .onChange(of: repliesNavigationState) { _ in }
            // Listen for clear review state notification
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ClearReviewState"))) { _ in
                selectedReviewForDetail = nil
                activeDiscoveryForDetail = nil
            }
            // Refresh reviews tab when a review is deleted anywhere in the app
            .onReceive(NotificationCenter.default.publisher(for: .reviewDeleted)) { _ in
                // Clear tab number cache to update counts immediately
                clearTabNumberCache()
                Task {
                    await viewModel.forceRefreshUserFavorites()
                }
            }
    }
    

    var body: some View {
        reviewDetailFullScreenCover
    }
    
    // (replies navigation handling moved to RepliesView.swift)
}



// (metadata helpers relocated alongside their callers)
// (review components moved to Views/Profile/UnifiedReviewsView.swift)

// MARK: - ProfileView Extension
extension ProfileView {
    // Read-only helper: pull a cached ProfileSummary snapshot using the resolved user id
    func getCachedProfileSummary() -> ProfileSummary? {
        guard FeatureFlags.enableProfileSummary else { return nil }
        // Resolve user id from view model first (fast path), else from auth if available
        if let idString = viewModel.user?.id ?? AuthService.shared.session?.user.id.uuidString {
            return CacheService.shared.load(type: ProfileSummary.self, for: "profile_summary_\(idString)")
        }
        return nil
    }
    var isCurrentUser: Bool {
        return authViewModel.user?.id == viewModel.user?.id
    }
    
    func clearTabNumberCache() {
        cachedTabNumbers.removeAll()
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
        // Navigate directly to ReviewDetailView
        selectedReviewForDetail = review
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

// MARK: - Followers Following View
struct RecentlyPlayedView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedSong: Song? = nil
    @State private var showActionDialog = false
    @State private var showReviewModal = false
    
    var body: some View {
        NavigationStack {
            ZStack {
                AppColors.background.ignoresSafeArea(edges: .top)
                
                VStack(spacing: 0) {
                    // Header
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Recently Listened")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                        
                        Text("Your latest music activity")
                            .appTextStyle(.body)
                            .foregroundColor(.secondary)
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
        .fullScreenCover(item: $selectedSongForDetail) { song in
            NavigationStack {
                NewSongDetailView(song: song)
                    .environmentObject(authViewModel)
            }
        }
        .sheet(isPresented: $showReviewModal) {
            if let song = selectedSong {
                UnifiedReviewView.create(
                    for: song,
                    isPresented: $showReviewModal,
                    onSuccess: {
                        // Refresh data after review is added
                        Task {
                            await viewModel.fetchListeningHistory()
                        }
                    }
                )
            }
        }
        .confirmationDialog("What would you like to do?", isPresented: $showActionDialog, titleVisibility: .visible) {
            Button("Review Song") { showReviewModal = true }
            Button("Cancel", role: .cancel) { }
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
                ForEach(uniqueRecentHistory(from: viewModel.listeningHistory, limit: 30)) { entry in
                    if let song = entry.song {
                        recentlyPlayedRow(song: song, timestamp: entry.timestamp)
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
    
    private func recentlyPlayedRow(song: Song, timestamp: Date) -> some View {
        HStack(spacing: 16) {
            // Song artwork
            ArtworkView(item: .song(song))
                .frame(width: 56, height: 56)
                .cornerRadius(12)
            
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
                .fill(AppColors.background)
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
        .contentShape(Rectangle())
    }
    
    private func formatTimestamp(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    private func sourceDisplayName(_ source: String) -> String {
        switch source.lowercased() {
        case "apple_music": return "Apple Music"
        case "spotify": return "Spotify"
        default: return source.capitalized
        }
    }
}

// Removed: EmptyFollowersFollowingView (unused legacy component)

// (replies components moved to Views/Profile/RepliesView.swift)

// MARK: - Dedupe Helper (file scope)
fileprivate func uniqueRecentHistory(from history: [ListeningHistory], limit: Int) -> [ListeningHistory] {
    var seenSongIds: Set<UUID> = []
    var unique: [ListeningHistory] = []
    for entry in history.sorted(by: { $0.timestamp > $1.timestamp }) {
        guard let song = entry.song else { continue }
        if !seenSongIds.contains(song.id) {
            unique.append(entry)
            seenSongIds.insert(song.id)
            if unique.count >= limit { break }
        }
    }
    return unique
}




