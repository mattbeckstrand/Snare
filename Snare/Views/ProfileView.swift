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
                            refreshTrigger: $refreshTrigger
                        )
                        .padding(.top, 16)
                        .padding(.bottom, 32)
                    }
                }
                .refreshable {
                    Task {
                        // Sync latest data from music platforms first
                        await ListeningHistoryService.shared.syncAllPlatforms()
                        
                        // Then refresh all data
                        async let favoritesTask = viewModel.fetchFavorites()
                        async let historyTask = viewModel.fetchListeningHistory()
                        async let followerTask = viewModel.fetchFollowerInfo()
                        
                        // Wait for all tasks to complete
                        await favoritesTask
                        await historyTask  
                        await followerTask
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
                ModernListeningHistoryView(viewModel: viewModel)
            case .editProfile:
                SettingsView()
                    .environmentObject(viewModel)
                    .environmentObject(authViewModel)
            case .followRequests:
                FollowRequestView() // Changed from FollowRequestsView
            case .followers:
                FollowListView(profiles: viewModel.followers, listType: .followers)
            case .following:
                FollowListView(profiles: viewModel.following, listType: .following)
            case .favoriteSongs:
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
            case .favoriteAlbums:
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
            case .favoriteArtists:
                FavoriteArtistsView(
                    favoriteArtists: $viewModel.favoriteArtists,
                    ratings: $artistRatings,
                    profileViewModel: viewModel,
                    onSelect: { artist in selectedArtist = IdentifiableString(artist) },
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
                
                // Fetch favorites if not already loaded
                if viewModel.favoriteSongs.isEmpty &&
                   viewModel.favoriteAlbums.isEmpty &&
                   viewModel.favoriteArtists.isEmpty {
                    await viewModel.fetchFavorites()
                }
                
                // Load ratings for favorites
                await loadAllRatings()
                
                // Fetch listening history if not already loaded
                if viewModel.listeningHistory.isEmpty {
                    // Try to sync first, then fetch
                    await ListeningHistoryService.shared.syncAllPlatforms()
                    await viewModel.fetchListeningHistory()
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            Task {
                await viewModel.refreshFavoritesData()
                await loadAllRatings()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .followerCountsChanged)) { _ in
            Task {
                await viewModel.fetchFollowerInfo()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .listeningHistorySynced)) { _ in
            Task {
                await viewModel.fetchListeningHistory()
            }
        }
        .onChange(of: refreshTrigger) { _ in
            Task {
                await loadAllRatings()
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



// MARK: - Debug Music History View
struct MusicHistoryDebugView: View {
    @StateObject private var viewModel = ProfileViewModel()
    @StateObject private var platformAuthViewModel = MusicPlatformAuthViewModel.shared
    @Environment(\.dismiss) private var dismiss
    
    @State private var isDebugging = false
    @State private var debugInfo: [String] = []
    @State private var platformConnections: [PlatformConnection] = []
    @State private var showConnectPlatforms = false
    
    var body: some View {
        NavigationView {
            List {
                Section("Platform Status") {
                    HStack {
                        Text("Spotify Authorized")
                        Spacer()
                        Text(platformAuthViewModel.isSpotifyAuthorized ? "✅" : "❌")
                    }
                    
                    HStack {
                        Text("Apple Music Authorized")
                        Spacer()
                        Text(platformAuthViewModel.isAppleMusicAuthorized ? "✅" : "❌")
                    }
                    
                    HStack {
                        Text("Platform Connections")
                        Spacer()
                        Text("\(platformConnections.count)")
                    }
                    
                    Button("Connect Music Platforms") {
                        showConnectPlatforms = true
                    }
                    .buttonStyle(.bordered)
                }
                
                Section("Listening History") {
                    HStack {
                        Text("History Count")
                        Spacer()
                        Text("\(viewModel.listeningHistory.count)")
                    }
                    
                    Button("Run Full Debug Check") {
                        Task {
                            await runDebugCheck()
                        }
                    }
                    .disabled(isDebugging)
                    
                    Button("Test Spotify Connection") {
                        Task {
                            await testSpotifyConnection()
                        }
                    }
                    .disabled(isDebugging)
                    
                    Button("Test Apple Music Connection") {
                        Task {
                            await testAppleMusicConnection()
                        }
                    }
                    .disabled(isDebugging)
                    
                    Button("Reset Apple Music Cache") {
                        Task {
                            await resetAppleMusicCache()
                        }
                    }
                    .disabled(isDebugging)
                    
                    if isDebugging {
                        ProgressView("Debugging...")
                    }
                }
                
                if !debugInfo.isEmpty {
                    Section("Debug Info") {
                        ForEach(debugInfo, id: \.self) { info in
                            Text(info)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                if !platformConnections.isEmpty {
                    Section("Platform Connections") {
                        ForEach(platformConnections, id: \.id) { connection in
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Platform: \(connection.platformId)")
                                    .font(.caption)
                                Text("Active: \(connection.isActive ? "Yes" : "No")")
                                    .font(.caption)
                                    .foregroundColor(connection.isActive ? .green : .red)
                                if let expires = connection.tokenExpiresAt {
                                    Text("Expires: \(expires.formatted())")
                                        .font(.caption)
                                        .foregroundColor(expires > Date() ? .green : .red)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Debug Music History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear {
            Task {
                await loadPlatformConnections()
            }
        }
        .sheet(isPresented: $showConnectPlatforms) {
            MusicPlatformConnectView(context: .profile) {
                // Refresh platform connections after connection
                Task {
                    await loadPlatformConnections()
                }
            }
            .environmentObject(platformAuthViewModel)
        }
    }
    
    private func loadPlatformConnections() async {
        do {
            let connections = try await SupabaseService.shared.fetchUserPlatformConnectionsAsync()
            await MainActor.run {
                self.platformConnections = connections
            }
        } catch {
            await MainActor.run {
                debugInfo.append("❌ Failed to load platform connections: \(error.localizedDescription)")
            }
        }
    }
    
    private func runDebugCheck() async {
        isDebugging = true
        debugInfo = []
        
        // Step 1: Check platform authorizations
        await MainActor.run {
            debugInfo.append("🔍 Checking platform authorizations...")
            debugInfo.append("Spotify: \(platformAuthViewModel.isSpotifyAuthorized ? "✅" : "❌")")
            debugInfo.append("Apple Music: \(platformAuthViewModel.isAppleMusicAuthorized ? "✅" : "❌")")
        }
        
        // Step 2: Check platform connections in database
        do {
            let connections = try await SupabaseService.shared.fetchUserPlatformConnectionsAsync()
            await MainActor.run {
                platformConnections = connections
                debugInfo.append("📊 Platform connections in DB: \(connections.count)")
                for connection in connections {
                    debugInfo.append("  - Platform \(connection.platformId): \(connection.isActive ? "Active" : "Inactive")")
                }
            }
        } catch {
            await MainActor.run {
                debugInfo.append("❌ Failed to fetch platform connections: \(error.localizedDescription)")
            }
        }
        
        // Step 3: Test Spotify access
        if platformAuthViewModel.isSpotifyAuthorized {
            do {
                let accessToken = await SpotifyAuthService.shared.getAccessToken()
                await MainActor.run {
                    debugInfo.append(accessToken != nil ? "✅ Spotify access token available" : "❌ No Spotify access token")
                }
                
                if accessToken != nil {
                    let recentTracks = try await SpotifyService.shared.getRecentlyPlayed(limit: 5)
                    await MainActor.run {
                        debugInfo.append("🎵 Spotify recent tracks: \(recentTracks.count)")
                    }
                }
            } catch {
                await MainActor.run {
                    debugInfo.append("❌ Spotify API error: \(error.localizedDescription)")
                }
            }
        }
        
        // Step 4: Test Apple Music access
        if platformAuthViewModel.isAppleMusicAuthorized {
            do {
                let recentTracks = try await AppleMusicService.shared.getRecentlyPlayed(limit: 5)
                await MainActor.run {
                    debugInfo.append("🎵 Apple Music recent tracks: \(recentTracks.count)")
                }
            } catch {
                await MainActor.run {
                    debugInfo.append("❌ Apple Music API error: \(error.localizedDescription)")
                }
            }
        }
        
        // Step 5: Test database query
        do {
            await viewModel.fetchListeningHistory()
            await MainActor.run {
                debugInfo.append("📊 Current listening history in DB: \(viewModel.listeningHistory.count)")
                for (index, item) in viewModel.listeningHistory.prefix(3).enumerated() {
                    debugInfo.append("  \(index + 1). \(item.song?.title ?? "Unknown") - \(item.timestamp.formatted())")
                }
            }
        } catch {
            await MainActor.run {
                debugInfo.append("❌ Failed to fetch listening history: \(error.localizedDescription)")
            }
        }
        
        // Step 6: Try a sync
        await MainActor.run {
            debugInfo.append("🔄 Attempting platform sync...")
        }
        
        await ListeningHistoryService.shared.syncAllPlatforms()
        
        // Step 7: Check if sync added new data
        do {
            await viewModel.fetchListeningHistory()
            await MainActor.run {
                debugInfo.append("📊 Listening history after sync:")
                debugInfo.append("   Raw entries: \(viewModel.listeningHistory.count)")
                debugInfo.append("   Unique songs: \(viewModel.listeningHistoryDisplay.count)")
                
                // Show top 5 most played songs
                let topSongs = viewModel.listeningHistoryDisplay.prefix(5)
                if !topSongs.isEmpty {
                    debugInfo.append("🎵 Top played songs:")
                    for (index, item) in topSongs.enumerated() {
                        debugInfo.append("   \(index + 1). \(item.song.title) - \(item.playCount) plays")
                    }
                }
                
                debugInfo.append("✅ Debug check complete!")
            }
        } catch {
            await MainActor.run {
                debugInfo.append("❌ Failed to fetch after sync: \(error.localizedDescription)")
            }
        }
        
        isDebugging = false
    }
    
    private func testSpotifyConnection() async {
        await MainActor.run {
            debugInfo.append("🎵 Testing Spotify connection...")
        }
        
        // Step 1: Check authorization status
        let isAuthorized = platformAuthViewModel.isSpotifyAuthorized
        await MainActor.run {
            debugInfo.append("  Authorization status: \(isAuthorized ? "✅" : "❌")")
        }
        
        if !isAuthorized {
            await MainActor.run {
                debugInfo.append("  ❌ Not authorized - please connect Spotify first")
            }
            return
        }
        
        // Step 2: Check for tokens in database
        do {
            let tokens = try await SpotifyAuthService.shared.getTokens()
            if let connection = tokens {
                await MainActor.run {
                    debugInfo.append("  ✅ Tokens found in database")
                    debugInfo.append("    Platform ID: \(connection.platformId)")
                    debugInfo.append("    Active: \(connection.isActive)")
                    if let expires = connection.tokenExpiresAt {
                        debugInfo.append("    Expires: \(expires.formatted())")
                        debugInfo.append("    Valid: \(expires > Date() ? "✅" : "❌ Expired")")
                    }
                }
            } else {
                await MainActor.run {
                    debugInfo.append("  ❌ No tokens found in database")
                    debugInfo.append("  💡 Try connecting Spotify again from Settings")
                }
                return
            }
        } catch {
            await MainActor.run {
                debugInfo.append("  ❌ Error fetching tokens: \(error.localizedDescription)")
            }
            return
        }
        
        // Step 3: Test API access
        do {
            let accessToken = await SpotifyAuthService.shared.getAccessToken()
            if accessToken != nil {
                await MainActor.run {
                    debugInfo.append("  ✅ Access token available")
                }
                
                // Test API call
                let tracks = try await SpotifyService.shared.getRecentlyPlayed(limit: 3)
                await MainActor.run {
                    debugInfo.append("  ✅ API call successful: \(tracks.count) tracks")
                    for (index, track) in tracks.enumerated() {
                        debugInfo.append("    \(index + 1). \(track.title) - \(track.artist)")
                    }
                }
            } else {
                await MainActor.run {
                    debugInfo.append("  ❌ No access token available")
                }
            }
        } catch {
            await MainActor.run {
                debugInfo.append("  ❌ API test failed: \(error.localizedDescription)")
            }
        }
    }
    
    private func testAppleMusicConnection() async {
        await MainActor.run {
            debugInfo.append("🍎 Testing Apple Music connection...")
        }
        
        // Step 1: Check authorization status
        let isAuthorized = platformAuthViewModel.isAppleMusicAuthorized
        await MainActor.run {
            debugInfo.append("  Authorization status: \(isAuthorized ? "✅" : "❌")")
        }
        
        if !isAuthorized {
            await MainActor.run {
                debugInfo.append("  ❌ Not authorized - please connect Apple Music first")
                debugInfo.append("  💡 Go to Settings > Apple Music and sign in")
            }
            return
        }
        
        // Step 2: Check detailed authorization status
        let detailedStatus = await AppleMusicAuthService.shared.getCurrentAuthStatus()
        await MainActor.run {
            debugInfo.append("  Detailed status: \(detailedStatus)")
        }
        
        // Step 3: Test API access
        do {
            let tracks = try await AppleMusicService.shared.getRecentlyPlayed(limit: 3)
            await MainActor.run {
                if tracks.isEmpty {
                    debugInfo.append("  ⚠️ API call successful but no tracks returned")
                    debugInfo.append("  💡 This could mean:")
                    debugInfo.append("    - No recent playback in Apple Music app")
                    debugInfo.append("    - Using Spotify instead of Apple Music")
                    debugInfo.append("    - Privacy settings blocking access")
                    debugInfo.append("    - No active Apple Music subscription")
                } else {
                    debugInfo.append("  ✅ API call successful: \(tracks.count) tracks")
                    for (index, track) in tracks.enumerated() {
                        debugInfo.append("    \(index + 1). \(track.title) - \(track.artist)")
                    }
                }
            }
        } catch {
            await MainActor.run {
                debugInfo.append("  ❌ API test failed: \(error.localizedDescription)")
            }
        }
    }
    
    private func resetAppleMusicCache() async {
        await MainActor.run {
            debugInfo.append("🔄 Resetting Apple Music sync cache...")
        }
        
        ListeningHistoryService.shared.resetAppleMusicHeuristicCache()
        
        await MainActor.run {
            debugInfo.append("✅ Apple Music cache reset successfully")
            debugInfo.append("💡 Try running sync again to reprocess all tracks")
        }
    }
}

// MARK: - Modern Listening History View
struct ModernListeningHistoryView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: ProfileViewModel // Use the existing viewModel instead of creating new one
    @State private var isLoading = false
    @State private var errorMessage: String? = nil
    @State private var showDebugView = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Modern Header with Stats
                VStack(spacing: 20) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Listening History")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundColor(.primary)
                            Text(getStatsText())
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        
                        HStack(spacing: 12) {
                            Button(action: {
                                showDebugView = true
                            }) {
                                Image(systemName: "gearshape.fill")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.secondary)
                                    .frame(width: 36, height: 36)
                                    .background(Color(.systemGray6))
                                    .clipShape(Circle())
                            }
                            
                            Button(action: {
                                dismiss()
                            }) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.primary)
                                    .frame(width: 36, height: 36)
                                    .background(Color(.systemGray6))
                                    .clipShape(Circle())
                            }
                        }
                    }
                    
                    // Modern Filter Pills
                    VStack(spacing: 16) {
                        // Time Period Pills
                        HStack(spacing: 8) {
                            ForEach(TimePeriod.allCases, id: \.self) { period in
                                Button(action: {
                                    viewModel.selectedTimePeriod = period
                                }) {
                                    Text(period.rawValue)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(viewModel.selectedTimePeriod == period ? .white : .primary)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(
                                            RoundedRectangle(cornerRadius: 20)
                                                .fill(viewModel.selectedTimePeriod == period ? Color.black : Color(.systemGray6))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 20)
                                                .stroke(Color(.systemGray4), lineWidth: viewModel.selectedTimePeriod == period ? 0 : 0.5)
                                        )
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                            Spacer()
                        }
                        
                        // Content Type Pills
                        HStack(spacing: 8) {
                            ForEach(ContentType.allCases, id: \.self) { type in
                                Button(action: {
                                    viewModel.selectedContentType = type
                                }) {
                                    HStack(spacing: 6) {
                                        Image(systemName: getContentTypeIcon(type))
                                            .font(.system(size: 12, weight: .medium))
                                        Text(type.rawValue)
                                            .font(.system(size: 14, weight: .medium))
                                    }
                                    .foregroundColor(viewModel.selectedContentType == type ? .white : .primary)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 20)
                                            .fill(viewModel.selectedContentType == type ? Color.black : Color(.systemGray6))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 20)
                                            .stroke(Color(.systemGray4), lineWidth: viewModel.selectedContentType == type ? 0 : 0.5)
                                    )
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                            Spacer()
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
                .background(
                    LinearGradient(
                        gradient: Gradient(colors: [Color.white, Color(.systemGray6).opacity(0.3)]),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    Rectangle()
                        .frame(height: 1)
                        .foregroundColor(Color(.systemGray5)),
                    alignment: .bottom
                )
                
                // Content
                if isLoading {
                    VStack(spacing: 24) {
                        ZStack {
                            Circle()
                                .stroke(Color(.systemGray5), lineWidth: 3)
                                .frame(width: 60, height: 60)
                            
                            ProgressView()
                                .scaleEffect(1.5)
                                .progressViewStyle(CircularProgressViewStyle(tint: .black))
                        }
                        
                        VStack(spacing: 8) {
                            Text("Loading your music history")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.primary)
                            Text("Analyzing your listening patterns...")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemGray6).opacity(0.3))
                } else if let errorMessage = errorMessage {
                    VStack(spacing: 28) {
                        ZStack {
                            Circle()
                                .fill(Color(.systemGray6))
                                .frame(width: 80, height: 80)
                            
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 32, weight: .medium))
                                .foregroundColor(.primary)
                        }
                        
                        VStack(spacing: 12) {
                            Text("Unable to Load History")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(.primary)
                            Text(errorMessage)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 32)
                        }
                        
                        Button("Try Again") {
                            Task {
                                await loadListeningHistory()
                            }
                        }
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 32)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color.black, Color(.systemGray)]),
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        )
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemGray6).opacity(0.3))
                    .padding()
                } else if getDisplayItemsCount() == 0 {
                    VStack(spacing: 28) {
                        ZStack {
                            Circle()
                                .fill(Color(.systemGray6))
                                .frame(width: 80, height: 80)
                            
                            Image(systemName: getEmptyStateIcon())
                                .font(.system(size: 32, weight: .light))
                                .foregroundColor(.secondary)
                        }
                        
                        VStack(spacing: 12) {
                            Text("No \(viewModel.selectedContentType.rawValue.lowercased()) found")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(.primary)
                            Text("Your music activity will appear here once you connect your music platforms and start listening")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 32)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemGray6).opacity(0.3))
                    .padding()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            switch viewModel.selectedContentType {
                            case .songs:
                                ForEach(viewModel.songDisplayItems, id: \.id) { item in
                                    createModernSongCard(item)
                                        .padding(.horizontal, 20)
                                }
                            case .albums:
                                ForEach(viewModel.albumDisplayItems, id: \.id) { item in
                                    createModernAlbumCard(item)
                                        .padding(.horizontal, 20)
                                }
                            case .artists:
                                ForEach(viewModel.artistDisplayItems, id: \.id) { item in
                                    createModernArtistCard(item)
                                        .padding(.horizontal, 20)
                                }
                            }
                        }
                        .padding(.vertical, 16)
                    }
                    .background(Color(.systemGray6).opacity(0.3))
                    .refreshable {
                        await loadListeningHistory()
                    }
                }
            }
            .navigationBarHidden(true)
        }
        .onAppear {
            Task {
                await loadListeningHistory()
            }
        }
        .onChange(of: viewModel.selectedTimePeriod) { newValue in
            viewModel.updateSelectedFilters(timePeriod: newValue)
        }
        .onChange(of: viewModel.selectedContentType) { newValue in
            viewModel.updateSelectedFilters(contentType: newValue)
        }
        .sheet(isPresented: $showDebugView) {
            MusicHistoryDebugView()
        }
    }
    
    private func getContentTypeIcon(_ type: ContentType) -> String {
        switch type {
        case .songs:
            return "music.note"
        case .albums:
            return "opticaldisc"
        case .artists:
            return "person.circle"
        }
    }
    
    @ViewBuilder
    private func createModernSongCard(_ item: SongDisplayItem) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                // Modern Album Art
                Group {
                    if let url = URL(string: item.song.albumArtUrl), !item.song.albumArtUrl.isEmpty {
                        CachedAsyncImage(urlString: item.song.albumArtUrl) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay(
                                    Image(systemName: "music.note")
                                        .font(.system(size: 20, weight: .light))
                                        .foregroundColor(.secondary)
                                )
                        }
                    } else {
                        // Placeholder when there's no URL
                        RoundedRectangle(cornerRadius: 12)
                            .fill(
                                LinearGradient(
                                    gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 20, weight: .light))
                                    .foregroundColor(.secondary)
                            )
                    }
                }
                .frame(width: 64, height: 64)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
                
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.song.title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(item.song.artist)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                            Text(formatDate(item.lastPlayed))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        
                        if !item.sources.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "music.note")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary)
                                Text(getSourcesDisplayText(item.sources))
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Spacer()
                        
                        // Modern play count badge
                        HStack(spacing: 4) {
                            Text("\(item.playCount)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                            Image(systemName: "play.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color.black, Color(.systemGray)]),
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        )
                    }
                }
                
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
        )
    }
    
    @ViewBuilder
    private func createModernAlbumCard(_ item: AlbumDisplayItem) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                // Modern Album Art
                Group {
                    if let url = URL(string: item.albumArtUrl), !item.albumArtUrl.isEmpty {
                        CachedAsyncImage(urlString: item.albumArtUrl) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay(
                                    Image(systemName: "opticaldisc")
                                        .font(.system(size: 20, weight: .light))
                                        .foregroundColor(.secondary)
                                )
                        }
                    } else {
                        // Placeholder when there's no URL
                        RoundedRectangle(cornerRadius: 12)
                            .fill(
                                LinearGradient(
                                    gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                Image(systemName: "opticaldisc")
                                    .font(.system(size: 20, weight: .light))
                                    .foregroundColor(.secondary)
                            )
                    }
                }
                .frame(width: 64, height: 64)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
                
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.albumName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(item.artistName)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                            Text(formatDate(item.lastPlayed))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        
                        if !item.sources.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "music.note")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary)
                                Text(getSourcesDisplayText(item.sources))
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Spacer()
                        
                        // Modern play count badge
                        HStack(spacing: 4) {
                            Text("\(item.playCount)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                            Image(systemName: "opticaldisc")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color.black, Color(.systemGray)]),
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        )
                    }
                }
                
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
        )
    }
    
    @ViewBuilder
    private func createModernArtistCard(_ item: ArtistDisplayItem) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                // Modern Artist Avatar
                Circle()
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 60, height: 60)
                    .overlay(
                        Image(systemName: "person.fill")
                            .font(.system(size: 24, weight: .light))
                            .foregroundColor(.secondary)
                    )
                
                // Content
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.artistName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text("Top song: \(item.topSong)")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                            Text(formatDate(item.lastPlayed))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        
                        if !item.sources.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "music.note")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary)
                                Text(getSourcesDisplayText(item.sources))
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Spacer()
                        
                        // Modern play count badge
                        HStack(spacing: 4) {
                            Text("\(item.playCount)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                            Image(systemName: "person.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color.black, Color(.systemGray)]),
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        )
                    }
                }
                
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
        )
    }
    
    private func loadListeningHistory() async {
        isLoading = true
        errorMessage = nil
        
        do {
            print("[DEBUG] ModernListeningHistoryView: Starting loadListeningHistory")
            print("[DEBUG] ModernListeningHistoryView: Current data - Raw: \(viewModel.listeningHistory.count), Processed: \(viewModel.listeningHistoryDisplay.count)")
            
            // Only sync if we don't have much data already
            if viewModel.listeningHistory.count < 50 {
                print("[DEBUG] ModernListeningHistoryView: Syncing platforms (low data count)")
                await ListeningHistoryService.shared.syncAllPlatforms()
            } else {
                print("[DEBUG] ModernListeningHistoryView: Skipping sync (sufficient data already exists)")
            }
            
            // Always fetch to ensure we have the latest data
            await viewModel.fetchListeningHistory()
            
            print("[DEBUG] ModernListeningHistoryView: After fetch - Raw: \(viewModel.listeningHistory.count), Processed: \(viewModel.listeningHistoryDisplay.count)")
            
            isLoading = false
        } catch {
            print("[DEBUG] ModernListeningHistoryView: Error loading - \(error)")
            isLoading = false
            errorMessage = "Failed to load listening history: \(error.localizedDescription)"
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let displayFormatter = DateFormatter()
        let now = Date()
        let timeInterval = now.timeIntervalSince(date)
        
        if timeInterval < 60 { // Less than 1 minute
            return "Just now"
        } else if timeInterval < 3600 { // Less than 1 hour
            let minutes = Int(timeInterval / 60)
            return "\(minutes)m ago"
        } else if timeInterval < 86400 { // Less than 1 day
            let hours = Int(timeInterval / 3600)
            return "\(hours)h ago"
        } else if timeInterval < 604800 { // Less than 1 week
            let days = Int(timeInterval / 86400)
            return "\(days)d ago"
        } else {
            displayFormatter.dateStyle = .short
            displayFormatter.timeStyle = .none
            return displayFormatter.string(from: date)
        }
    }
    
    private func getSourceDisplayName(_ source: String) -> String? {
        switch source.lowercased() {
        case "apple_music":
            return "AM"
        case "spotify":
            return "SP"
        default:
            return nil
        }
    }
    
    private func getSourcesDisplayText(_ sources: Set<String>) -> String {
        let sourceEmojis = sources.compactMap { getSourceDisplayName($0) }
        return sourceEmojis.joined(separator: " ")
    }
    
    private func getStatsText() -> String {
        let filteredCount = getDisplayItemsCount()
        let timePeriodText = viewModel.selectedTimePeriod.rawValue.lowercased()
        let contentTypeText = viewModel.selectedContentType.rawValue.lowercased()
        
        return "\(filteredCount) \(contentTypeText) • \(timePeriodText)"
    }
    
    private func getDisplayItemsCount() -> Int {
        switch viewModel.selectedContentType {
        case .songs:
            return viewModel.songDisplayItems.count
        case .albums:
            return viewModel.albumDisplayItems.count
        case .artists:
            return viewModel.artistDisplayItems.count
        }
    }
    
    private func getEmptyStateIcon() -> String {
        switch viewModel.selectedContentType {
        case .songs:
            return "music.note.list"
        case .albums:
            return "opticaldisc"
        case .artists:
            return "person.2"
        }
    }
    
    @ViewBuilder
    private func createSongRowView(_ item: SongDisplayItem) -> some View {
        HStack {
            // Album art or placeholder
            Group {
                if let url = URL(string: item.song.albumArtUrl), !item.song.albumArtUrl.isEmpty {
                    CachedAsyncImage(urlString: item.song.albumArtUrl) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color(.systemGray5)
                            .overlay(
                                ProgressView()
                                    .scaleEffect(0.8)
                            )
                    }
                } else {
                    Color(.systemGray5)
                        .overlay(
                            Image(systemName: "music.note")
                                .foregroundColor(.gray)
                        )
                }
            }
            .frame(width: 50, height: 50)
            .cornerRadius(8)
            
            VStack(alignment: .leading, spacing: 6) {
                Text(item.song.title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text(item.song.artist)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                HStack {
                    Text("Last played \(formatDate(item.lastPlayed))")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(.secondary)
                    Spacer()
                    // Play count badge - elegant black and white
                    HStack(spacing: 4) {
                        Image(systemName: "play.circle")
                            .foregroundColor(.primary)
                            .font(.system(size: 12, weight: .medium))
                        Text("\(item.playCount)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.primary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(.systemGray6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color(.systemGray4), lineWidth: 0.5)
                    )
                    .cornerRadius(12)
                    
                    if !item.sources.isEmpty {
                        Text(getSourcesDisplayText(item.sources))
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(.systemGray5))
                            .cornerRadius(6)
                    }
                }
            }
            
            Spacer()
        }
    }
    
    @ViewBuilder
    private func createAlbumRowView(_ item: AlbumDisplayItem) -> some View {
        HStack {
            // Album art or placeholder
            Group {
                if let url = URL(string: item.albumArtUrl), !item.albumArtUrl.isEmpty {
                    CachedAsyncImage(urlString: item.albumArtUrl) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color(.systemGray5)
                            .overlay(
                                ProgressView()
                                    .scaleEffect(0.8)
                            )
                    }
                } else {
                    Color(.systemGray5)
                        .overlay(
                            Image(systemName: "opticaldisc")
                                .foregroundColor(.gray)
                        )
                }
            }
            .frame(width: 50, height: 50)
            .cornerRadius(8)
            
            VStack(alignment: .leading, spacing: 6) {
                Text(item.albumName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text(item.artistName)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                HStack {
                    Text("Last played \(formatDate(item.lastPlayed))")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(.secondary)
                    Spacer()
                    // Play count badge - elegant black and white
                    HStack(spacing: 4) {
                        Image(systemName: "opticaldisc")
                            .foregroundColor(.primary)
                            .font(.system(size: 12, weight: .medium))
                        Text("\(item.playCount)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.primary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(.systemGray6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color(.systemGray4), lineWidth: 0.5)
                    )
                    .cornerRadius(12)
                    
                    if !item.sources.isEmpty {
                        Text(getSourcesDisplayText(item.sources))
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(.systemGray5))
                            .cornerRadius(6)
                    }
                }
            }
            
            Spacer()
        }
    }
    
    @ViewBuilder
    private func createArtistRowView(_ item: ArtistDisplayItem) -> some View {
        HStack {
            // Artist placeholder
            Circle()
                .fill(Color(.systemGray5))
                .frame(width: 50, height: 50)
                .overlay(
                    Image(systemName: "person.fill")
                        .foregroundColor(.gray)
                        .font(.title2)
                )
            
            VStack(alignment: .leading, spacing: 6) {
                Text(item.artistName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text("Top song: \(item.topSong)")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                HStack {
                    Text("Last played \(formatDate(item.lastPlayed))")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(.secondary)
                    Spacer()
                    // Play count badge - elegant black and white
                    HStack(spacing: 4) {
                        Image(systemName: "person.circle")
                            .foregroundColor(.primary)
                            .font(.system(size: 12, weight: .medium))
                        Text("\(item.playCount)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.primary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(.systemGray6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color(.systemGray4), lineWidth: 0.5)
                    )
                    .cornerRadius(12)
                    
                    if !item.sources.isEmpty {
                        Text(getSourcesDisplayText(item.sources))
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(.systemGray5))
                            .cornerRadius(6)
                    }
                }
            }
            
            Spacer()
        }
    }
}

#Preview {
    ProfileView()
        .environmentObject(AuthViewModel())
        .environmentObject(MusicPlatformAuthViewModel())
} 
