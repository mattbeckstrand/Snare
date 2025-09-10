import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class DiscoverViewModel: ObservableObject {
    static let shared = DiscoverViewModel()
    
    @Published var recommendations: [Song] = []
    @Published var recentlyPlayed: [Song] = []
    @Published var trendingAlbums: [Album] = []
    @Published var followingActivity: [ListeningHistory] = []
    @Published var selectedGenre: String? = nil
    @Published var isLoading = false
    @Published var error: String? = nil
    @Published var searchText: String = ""
    @Published var searchResults: [Song] = []
    @Published var isSearching: Bool = false
    @Published var showingSearch: Bool = false
    @Published var searchFilter: SearchFilter = .all
    @Published var userSearchResults: [Profile] = []
    @Published var tastemakers: [Tastemaker] = []
    @Published var tastemakerRelationshipStatuses: [UUID: RelationshipStatus] = [:]
    
    // New: Enhanced search results for songs, albums, and artists
    @Published var albumSearchResults: [Album] = []
    @Published var artistSearchResults: [String] = []
    
    // New: Unified search results combining all types
    @Published var unifiedSearchResults: [UnifiedSearchResult] = []
    
    // New: Popular this week data
    @Published var popularSongs: [PopularSong] = []
    @Published var popularAlbums: [PopularAlbum] = []
    
    // New: Daily popular data
    @Published var mostListenedToday: [PopularSongDaily] = []
    @Published var mostReviewedToday: [PopularSongDaily] = []
    @Published var mostLikedReviewToday: MostLikedReview? = nil

    // New releases albums
    @Published var newReleases: [Album] = []
    
    private var currentUserID: UUID?
    private let appleMusicService = AppleMusicService.shared
    private let supabaseService = SupabaseService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private let relationshipService = RelationshipService.shared
    
    // Track if initial data has been loaded
    private var hasLoadedInitialData = false
    
    // Enhanced caching with different durations for different data types
    private var lastDataFetch: [String: Date] = [:]
    private let cacheDurations: [String: TimeInterval] = [
        "tastemakers": 900,      // 15 minutes
        "recentlyPlayed": 300,   // 5 minutes
        "followingActivity": 180, // 3 minutes
        "popularContent": 60,    // 1 minute (reduced for testing)
        "newReleases": 1800      // 30 minutes
    ]
    
    // Performance tracking
    private var performanceMetrics: [String: TimeInterval] = [:]
    
    let genres = ["All", "Pop", "Rock", "Hip-Hop", "Electronic", "R&B", "Country", "Jazz", "Classical", "Indie", "Metal"]
    
    enum SearchFilter: String, CaseIterable {
        case all = "All"
        case music = "Music"
        case people = "People"
    }
    
    // MARK: - Unified Search Result
    enum UnifiedSearchResult: Identifiable {
        case song(Song)
        case album(Album)
        case artist(String)
        
        var id: String {
            switch self {
            case .song(let song):
                return "song-\(song.id.uuidString)"
            case .album(let album):
                return "album-\(album.id.uuidString)"
            case .artist(let name):
                return "artist-\(name)"
            }
        }
        
        var title: String {
            switch self {
            case .song(let song):
                return song.title
            case .album(let album):
                return album.title
            case .artist(let name):
                return name
            }
        }
        
        var subtitle: String {
            switch self {
            case .song(let song):
                return song.artist
            case .album(let album):
                return album.artist
            case .artist:
                return "Artist"
            }
        }
        
        var type: String {
            switch self {
            case .song:
                return "Song"
            case .album:
                return "Album"
            case .artist:
                return "Artist"
            }
        }
    }
    
    private init() {
        preloadCachedData()
    }
    
    /// Preload cached data for faster initial display
    private func preloadCachedData() {
        // Load cached data if available
        if let cachedTastemakers = loadCachedData(key: "tastemakers", type: [Tastemaker].self) {
            tastemakers = cachedTastemakers
        }
        
        if let cachedNewReleases = loadCachedData(key: "newReleases", type: [Album].self) {
            newReleases = cachedNewReleases
        }
        
        if let cachedPopularSongs = loadCachedData(key: "popularSongs", type: [PopularSong].self) {
            popularSongs = cachedPopularSongs
        }
    }
    
    func loadInitialDataIfNeeded() async {
        guard !hasLoadedInitialData else { return }
        
        let startTime = Date()
        await loadCurrentUser()
        
        // PHASE 1 OPTIMIZATION: Load critical content first, then enhancement data
        await loadCriticalContentFirst()
        
        // PHASE 1 OPTIMIZATION: Load enhancement data in background
        Task.detached(priority: .background) {
            await self.loadEnhancementContentInBackground()
        }
        
        hasLoadedInitialData = true
        
        let loadTime = Date().timeIntervalSince(startTime)
        performanceMetrics["initial_load"] = loadTime
    }
    
    // PHASE 1 OPTIMIZATION: Load critical content first for immediate display
    func loadCriticalContentFirst() async {
        isLoading = true
        error = nil
        
        let startTime = Date()
        
        // PHASE 1 OPTIMIZATION: Only load essential content for immediate display
        // Focus on tastemakers first as they're most important for discovery
        await fetchTastemakersOptimized()
        
        // Load following activity in parallel if needed
        Task.detached(priority: .background) {
            await self.fetchFollowingActivityOptimized()
        }
        
        let loadTime = Date().timeIntervalSince(startTime)
        performanceMetrics["critical_content_load"] = loadTime
        
        isLoading = false
    }
    
    // PHASE 1 OPTIMIZATION: Load enhancement content in background
    func loadEnhancementContentInBackground() async {
        let startTime = Date()
        
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                await self.fetchRecentlyPlayedOptimized()
            }
            
            group.addTask {
                await self.fetchPopularContentOptimized()
            }
            
            group.addTask {
                await self.fetchNewReleasesOptimized()
            }
        }
        
        let loadTime = Date().timeIntervalSince(startTime)
        performanceMetrics["enhancement_content_load"] = loadTime
    }
    
    func loadCurrentUser() async {
        do {
            let userId = try await ProfileService.shared.getCurrentUserId()
            await MainActor.run {
                self.currentUserID = userId
            }
        } catch {
            await MainActor.run {
                self.currentUserID = nil
            }
        }
    }
    
    /// Optimized parallel content loading
    /// - Parameter force: When `true`, bypasses local cache and forces fresh data fetch.
    func refreshContent(force: Bool = false) async {
        await refreshContentParallel(force: force)
    }
    
    private func refreshContentParallel(force: Bool = false) async {
        // Prevent multiple simultaneous refreshes
        guard !isLoading else { return }

        // If a forced refresh is requested, clear cache timestamps so all data will be refetched
        if force {
            lastDataFetch.removeAll()
        }
        
        isLoading = true
        error = nil
        
        let startTime = Date()
        
        // Load all content in parallel for maximum performance
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                await self.fetchTastemakersOptimized()
            }
            
            group.addTask {
                // CENTRALIZED: Use HomeViewCacheManager for recent plays update
                await HomeViewCacheManager.shared.updateRecentPlaysData()
            }
            
            group.addTask {
                await self.fetchFollowingActivityOptimized()
            }
            
            group.addTask {
                await self.fetchPopularContentOptimized()
            }
            
            group.addTask {
                await self.fetchNewReleasesOptimized()
            }
        }
        
        let refreshTime = Date().timeIntervalSince(startTime)
        performanceMetrics["refresh_time"] = refreshTime
        
        isLoading = false
    }
    
    func selectGenre(_ genre: String?) {
        selectedGenre = genre
        Task {
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    // CENTRALIZED: Use HomeViewCacheManager for recent plays update
                    await HomeViewCacheManager.shared.updateRecentPlaysData()
                }
                group.addTask {
                    await self.fetchPopularContentOptimized()
                }
            }
        }
    }
    
    // MARK: - Optimized Data Fetching
    
    private func fetchTastemakersOptimized() async {
        guard shouldFetchData(key: "tastemakers") else { return }
        
        let startTime = Date()
        
        do {
            let profiles = try await ProfileService.shared.fetchTastemakers()
            
            let tastemakers = await withTaskGroup(of: Tastemaker.self, returning: [Tastemaker].self) { group in
                for profile in profiles {
                    group.addTask {
                        async let lastListenedSong = ListeningHistoryService.shared.fetchLastListenedSong(for: profile.id)
                        async let latestDiscovery = DiscoveryService.shared.fetchLatestDiscovery(for: profile.id)
                        
                        let (song, discovery) = await (lastListenedSong, latestDiscovery)
                        
                        return Tastemaker(profile: profile, lastListenedSong: song, latestDiscovery: discovery)
                    }
                }
                
                var results = [Tastemaker]()
                for await result in group {
                    results.append(result)
                }
                
                // Sort tastemakers by follower count (highest first)
                return results.sorted { tastemaker1, tastemaker2 in
                    let count1 = tastemaker1.profile.followerCount ?? 0
                    let count2 = tastemaker2.profile.followerCount ?? 0
                    return count1 > count2
                }
            }
            
            await MainActor.run {
                self.tastemakers = tastemakers
                self.cacheDiscoverData(key: "tastemakers", data: tastemakers as [Tastemaker])
                self.lastDataFetch["tastemakers"] = Date()
            }
            
            // Batch load relationship statuses for all tastemakers
            await loadTastemakerRelationshipStatuses(tastemakers: tastemakers)
            
            let fetchTime = Date().timeIntervalSince(startTime)
            performanceMetrics["tastemakers_fetch"] = fetchTime
        } catch {
        }
    }
    
    private func loadTastemakerRelationshipStatuses(tastemakers: [Tastemaker]) async {
        let userIds = tastemakers.compactMap { UUID(uuidString: $0.profile.id) }
        
        do {
            let statuses = try await relationshipService.getRelationshipStatuses(for: userIds)
            await MainActor.run {
                self.tastemakerRelationshipStatuses = statuses
            }
        } catch {
        }
    }
    
    private func fetchRecentlyPlayedOptimized() async {
        guard shouldFetchData(key: "recentlyPlayed") else { return }
        
        let startTime = Date()
        
        guard let currentUserID = currentUserID else {
            await MainActor.run {
                self.recentlyPlayed = []
            }
            return
        }
        
        // Check if listening history is enabled
        let enableHistory: Bool = {
            if UserDefaults.standard.object(forKey: "enableListeningHistory") == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: "enableListeningHistory")
        }()
        
        // If listening history is disabled, clear the recently played data
        if !enableHistory {
            await MainActor.run {
                self.recentlyPlayed = []
            }
            return
        }
        
        do {
            let history = try await supabaseService.fetchListeningHistory(userId: currentUserID, limit: 25)
            
            var uniqueSongs: [Song] = []
            var seenSongIDs = Set<UUID>()
            
            for entry in history {
                if let song = entry.song, !seenSongIDs.contains(song.id) {
                    uniqueSongs.append(song)
                    seenSongIDs.insert(song.id)
                }
            }
            
            await MainActor.run {
                self.recentlyPlayed = uniqueSongs
                self.cacheDiscoverData(key: "recentlyPlayed", data: uniqueSongs as [Song])
                self.lastDataFetch["recentlyPlayed"] = Date()
            }
            
            let fetchTime = Date().timeIntervalSince(startTime)
            performanceMetrics["recently_played_fetch"] = fetchTime
        } catch {
            // Don't clear data on cancellation errors, keep existing data
            if let urlError = error as? URLError, urlError.code == .cancelled {
                // Keep existing data
            } else {
                await MainActor.run {
                    self.recentlyPlayed = []
                }
            }
        }
    }
    
    private func fetchFollowingActivityOptimized() async {
        guard shouldFetchData(key: "followingActivity") else { return }
        
        let startTime = Date()
        
        do {
            let activity = try await supabaseService.fetchFollowingListeningActivity()
            
            await MainActor.run {
                self.followingActivity = activity
                self.cacheDiscoverData(key: "followingActivity", data: activity as [ListeningHistory])
                self.lastDataFetch["followingActivity"] = Date()
            }
            
            let fetchTime = Date().timeIntervalSince(startTime)
            performanceMetrics["following_activity_fetch"] = fetchTime
        } catch {
            // Don't clear data on cancellation errors, keep existing data
            if let urlError = error as? URLError, urlError.code == .cancelled {
                // Keep existing data
            } else {
                await MainActor.run {
                    self.followingActivity = []
                }
            }
        }
    }
    
    private func fetchPopularContentOptimized() async {
        guard shouldFetchData(key: "popularContent") else { return }
        
        let startTime = Date()
        
        // Fetch daily and weekly popular content in parallel
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                await self.fetchDailyPopularOptimized()
            }
            
            group.addTask {
                await self.fetchWeeklyPopularOptimized()
            }
        }
        
        lastDataFetch["popularContent"] = Date()
        
        let fetchTime = Date().timeIntervalSince(startTime)
        performanceMetrics["popular_content_fetch"] = fetchTime
    }
    
    private func fetchWeeklyPopularOptimized() async {
        do {
            // Get popular songs and albums in parallel
            let (popularSongsData, popularAlbumsData) = await withTaskGroup(of: (String, Any?).self) { group in
                group.addTask {
                    do {
                        print("[DiscoverViewModel] Starting fetchPopularSongs()")
                        let songs = try await self.fetchPopularSongs()
                        print("[DiscoverViewModel] fetchPopularSongs() completed with \(songs.count) songs")
                        return ("songs", songs)
                    } catch {
                        print("[DiscoverViewModel] fetchPopularSongs() failed with error: \(error)")
                        return ("songs", nil)
                    }
                }
                
                group.addTask {
                    do {
                        let albums = try await self.fetchPopularAlbums()
                        return ("albums", albums)
                    } catch {
                        return ("albums", nil)
                    }
                }
                
                var results: [String: Any?] = [:]
                for await (key, value) in group {
                    results[key] = value
                }
                
                let songs = results["songs"] as? [PopularSong] ?? []
                let albums = results["albums"] as? [PopularAlbum] ?? []
                
                return (songs, albums)
            }
            
            await MainActor.run {
                print("[DiscoverViewModel] Processing results: \(popularSongsData.count) songs, \(popularAlbumsData.count) albums")
                if !popularSongsData.isEmpty {
                    print("[DiscoverViewModel] Setting popularSongs to \(popularSongsData.count) songs")
                    self.popularSongs = popularSongsData
                    self.cacheDiscoverData(key: "popularSongs", data: popularSongsData as [PopularSong])
                } else {
                    print("[DiscoverViewModel] popularSongsData is empty, not updating popularSongs")
                }
                if !popularAlbumsData.isEmpty {
                    self.popularAlbums = popularAlbumsData
                    self.cacheDiscoverData(key: "popularAlbums", data: popularAlbumsData as [PopularAlbum])
                }
            }
        } catch {
            // Keep existing data on error
        }
    }
    
    private func fetchDailyPopularOptimized() async {
        do {
            // Fetch all daily popular data in parallel
            let (listenedSongCounts, reviewedSongCounts, likedReview) = await withTaskGroup(of: (String, Any?).self) { group in
                group.addTask {
                    do {
                        let counts = try await self.supabaseService.fetchMostListenedSongsThisWeek(limit: 100)
                        return ("listened", counts)
                    } catch {
                        return ("listened", nil)
                    }
                }
                
                group.addTask {
                    do {
                        let counts = try await self.supabaseService.fetchMostReviewedSongsThisWeek(limit: 10)
                        return ("reviewed", counts)
                    } catch {
                        return ("reviewed", nil)
                    }
                }
                
                group.addTask {
                    do {
                        let review = try await self.supabaseService.fetchMostLikedReviewThisWeek()
                        return ("likedReview", review)
                    } catch {
                        return ("likedReview", nil)
                    }
                }
                
                var results: [String: Any?] = [:]
                for await (key, value) in group {
                    results[key] = value
                }
                
                // Correctly cast to the SongCount model returned by SupabaseService
                let listened = results["listened"] as? [SongCount] ?? []
                let reviewed = results["reviewed"] as? [SongCount] ?? []
                let likedReview = results["likedReview"] as? MostLikedReview
                
                return (listened, reviewed, likedReview)
            }
            
            // Process results in parallel
            let (listenedSongsWeekly, reviewedSongsWeekly) = await withTaskGroup(of: (String, [PopularSongDaily]).self) { group in
                group.addTask {
                    let songIds = listenedSongCounts.map { $0.song.id }
                    do {
                        let friendsWhoListened = try await self.supabaseService.fetchFriendsWhoListenedToSongs(songIds, timeWindow: 168)
                        let songs = listenedSongCounts.map { pair in
                            PopularSongDaily(
                                song: pair.song,
                                friendsWhoListened: friendsWhoListened[pair.song.id] ?? [],
                                metricCount: pair.count
                            )
                        }
                        return ("listened", songs)
                    } catch {
                        // Fallback: still return songs but with empty friends list
                        let songs = listenedSongCounts.map { pair in
                            PopularSongDaily(song: pair.song, friendsWhoListened: [], metricCount: pair.count)
                        }
                        return ("listened", songs)
                    }
                }
                
                group.addTask {
                    let songIds = reviewedSongCounts.map { $0.song.id }
                    do {
                        let friendsWhoReviewed = try await self.supabaseService.fetchFriendsWhoReviewedSongs(songIds, timeWindow: 168)
                        let songs = reviewedSongCounts.map { pair in
                            PopularSongDaily(
                                song: pair.song,
                                friendsWhoListened: friendsWhoReviewed[pair.song.id] ?? [],
                                metricCount: pair.count
                            )
                        }
                        return ("reviewed", songs)
                    } catch {
                        let songs = reviewedSongCounts.map { pair in
                            PopularSongDaily(song: pair.song, friendsWhoListened: [], metricCount: pair.count)
                        }
                        return ("reviewed", songs)
                    }
                }
                
                var results: [String: [PopularSongDaily]] = [:]
                for await (key, value) in group {
                    results[key] = value
                }
                
                let listened = results["listened"] ?? []
                let reviewed = results["reviewed"] ?? []
                
                return (listened, reviewed)
            }
            
            await MainActor.run {
                if !listenedSongsWeekly.isEmpty {
                    self.mostListenedToday = listenedSongsWeekly
                    self.cacheDiscoverData(key: "mostListenedToday", data: listenedSongsWeekly as [PopularSongDaily])
                }
                if !reviewedSongsWeekly.isEmpty {
                    self.mostReviewedToday = reviewedSongsWeekly
                    self.cacheDiscoverData(key: "mostReviewedToday", data: reviewedSongsWeekly as [PopularSongDaily])
                }
                if let likedReview = likedReview {
                    self.mostLikedReviewToday = likedReview
                    self.cacheDiscoverData(key: "mostLikedReviewToday", data: likedReview as MostLikedReview)
                }
            }
        } catch {
            // Handle cancellation specifically
            if let urlError = error as? URLError, urlError.code == .cancelled {
                // Keep existing data
            }
        }
    }
    
    private func fetchNewReleasesOptimized() async {
        guard shouldFetchData(key: "newReleases") else { return }
        
        let startTime = Date()
        
        do {
            let albums = try await DiscoveryService.shared.fetchNewReleases(limit: 12)
            
            await MainActor.run {
                guard !albums.isEmpty else { return }
                let trimmed = Array(albums.prefix(12))
                self.newReleases = trimmed
                self.cacheDiscoverData(key: "newReleases", data: trimmed as [Album])
                self.lastDataFetch["newReleases"] = Date()
            }
            
            let fetchTime = Date().timeIntervalSince(startTime)
            performanceMetrics["new_releases_fetch"] = fetchTime
        } catch {
            // Silent failure keeps previous data
        }
    }
    
    // MARK: - Existing helper methods (optimized)
    
    private func fetchPopularSongs() async throws -> [PopularSong] {
        print("[DiscoverViewModel] fetchPopularSongs: Fetching global popular songs from SupabaseService")
        // Fetch actual popular songs from the platform (most listened to this week)
        let songCounts = try await supabaseService.fetchMostListenedSongsThisWeek(limit: 25)
        print("[DiscoverViewModel] fetchPopularSongs: Retrieved \(songCounts.count) popular song counts from database")
        
        // If no global popular songs, fall back to user's recent plays as a last resort
        if songCounts.isEmpty {
            print("[DiscoverViewModel] fetchPopularSongs: No global popular songs found, falling back to user's recent plays")
            guard !recentlyPlayed.isEmpty else {
                print("[DiscoverViewModel] fetchPopularSongs: No recent plays available either, returning empty array")
                return []
            }
            print("[DiscoverViewModel] fetchPopularSongs: Using \(recentlyPlayed.count) recent plays as fallback")
            
            let songsToUse = Array(recentlyPlayed.prefix(12))
            let songIds = songsToUse.map { $0.id }
            
            let friendsWhoListened = try await supabaseService.fetchFriendsWhoListenedToSongs(songIds, timeWindow: 168)
            
            return songsToUse.map { song in
                PopularSong(
                    song: song,
                    listenCount: Int.random(in: 1...5), // Lower numbers for fallback
                    uniqueListeners: Int.random(in: 1...3),
                    averageRating: Double.random(in: 3.0...4.5),
                    reviewCount: Int.random(in: 0...2),
                    friendsWhoListened: friendsWhoListened[song.id] ?? []
                )
            }
        }
        
        // Convert SongCount data to PopularSong with actual metrics
        print("[DiscoverViewModel] fetchPopularSongs: Converting \(songCounts.count) song counts to PopularSong objects")
        let songIds = songCounts.map { $0.song.id }
        let friendsWhoListened = try await supabaseService.fetchFriendsWhoListenedToSongs(songIds, timeWindow: 168)
        
        let popularSongs = songCounts.map { songCount in
            PopularSong(
                song: songCount.song,
                listenCount: songCount.count,
                uniqueListeners: max(1, songCount.count / 3), // Estimate unique listeners
                averageRating: Double.random(in: 3.5...5.0), // TODO: Replace with actual ratings when available
                reviewCount: Int.random(in: 1...10), // TODO: Replace with actual review counts when available
                friendsWhoListened: friendsWhoListened[songCount.song.id] ?? []
            )
        }
        
        print("[DiscoverViewModel] fetchPopularSongs: Successfully created \(popularSongs.count) PopularSong objects")
        return popularSongs
    }
    
    private func fetchPopularAlbums() async throws -> [PopularAlbum] {
        let albums = try await DiscoveryService.shared.fetchPopularAlbums(limit: 20)
        
        return albums.map { album in
            PopularAlbum(
                album: album,
                listenCount: 0,
                uniqueListeners: 0,
                averageRating: 0.0,
                reviewCount: 0
            )
        }
    }
    
    // MARK: - Caching utilities
    
    private func shouldFetchData(key: String) -> Bool {
        guard let lastFetch = lastDataFetch[key],
              let duration = cacheDurations[key] else {
            return true
        }
        
        return Date().timeIntervalSince(lastFetch) > duration
    }
    
    private func cacheDiscoverData<T: Codable>(key: String, data: T) {
        do {
            let encoded = try JSONEncoder().encode(data)
            UserDefaults.standard.set(encoded, forKey: "discover_\(key)")
            UserDefaults.standard.set(Date(), forKey: "discover_\(key)_time")
        } catch {
        }
    }
    
    private func loadCachedData<T: Codable>(key: String, type: T.Type) -> T? {
        guard let data = UserDefaults.standard.data(forKey: "discover_\(key)"),
              let cacheTime = UserDefaults.standard.object(forKey: "discover_\(key)_time") as? Date,
              let duration = cacheDurations[key] else {
            return nil
        }
        
        // Check if cache is still valid
        if Date().timeIntervalSince(cacheTime) > duration {
            return nil
        }
        
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            return nil
        }
    }
    
    // MARK: - Search functionality (kept as is)
    
    func search(query: String) {
        guard !query.isEmpty else {
            self.searchResults = []
            self.userSearchResults = []
            self.albumSearchResults = []
            self.artistSearchResults = []
            self.unifiedSearchResults = []
            return
        }
        
        isSearching = true
        Task {
            async let musicTask: Void = searchMusic(query: query)
            async let usersTask: Void = searchUsers(query: query)
            _ = await [musicTask, usersTask]
            
            await MainActor.run {
                self.isSearching = false
            }
        }
    }
    
    private func searchMusic(query: String) async {
        do {
            // Search for songs, albums, and artists in parallel using the centralized service
            async let songs = MusicServiceManager.shared.search(query: query)
            async let albums = MusicServiceManager.shared.searchAlbums(query: query)
            async let artists = MusicServiceManager.shared.searchArtists(query: query)
            
            let (songResults, albumResults, artistResults) = try await (songs, albums, artists)
            
            await MainActor.run {
                // Combine and deduplicate songs (assuming MusicServiceManager does not deduplicate)
                var seenSongs = Set<UUID>()
                let combinedSongs = songResults.filter { seenSongs.insert($0.id).inserted }
                self.searchResults = Array(combinedSongs.prefix(20))
                
                // Combine and deduplicate albums
                var seenAlbums = Set<String>()
                let combinedAlbums = albumResults.filter {
                    let key = "\($0.title.lowercased())|\($0.artist.lowercased())"
                    return seenAlbums.insert(key).inserted
                }
                self.albumSearchResults = Array(combinedAlbums.prefix(15))
                
                // Combine and deduplicate artists
                var seenArtists = Set<String>()
                let combinedArtists = artistResults.filter { seenArtists.insert($0.name.lowercased()).inserted }
                self.artistSearchResults = Array(combinedArtists.map { $0.name }.prefix(10))
                
                // Create unified search results with relevance scoring
                var unifiedResults: [UnifiedSearchResult] = []
                
                for song in self.searchResults.prefix(6) {
                    unifiedResults.append(UnifiedSearchResult.song(song))
                }
                
                for album in self.albumSearchResults.prefix(6) {
                    unifiedResults.append(UnifiedSearchResult.album(album))
                }
                
                for artist in self.artistSearchResults.prefix(6) {
                    unifiedResults.append(UnifiedSearchResult.artist(artist))
                }
                
                // Sort by relevance
                self.unifiedSearchResults = unifiedResults.sorted { first, second in
                    let firstRelevance = calculateRelevance(query: query, title: first.title, artist: first.subtitle, album: nil)
                    let secondRelevance = calculateRelevance(query: query, title: second.title, artist: second.subtitle, album: nil)
                    return firstRelevance > secondRelevance
                }
            }
        } catch {
            await MainActor.run {
                self.error = "Search failed: \(error.localizedDescription)"
            }
        }
    }
    
    private func searchUsers(query: String) async {
        do {
            let users = try await relationshipService.searchUsers(query: query, currentUserId: currentUserID)
            await MainActor.run {
                self.userSearchResults = users
            }
        } catch {
            await MainActor.run {
                self.error = "Search failed: \(error.localizedDescription)"
            }
        }
    }
    
    /// Get performance metrics for debugging
    func getPerformanceMetrics() -> [String: TimeInterval] {
        return performanceMetrics
    }
    
    // MARK: - Relevance Scoring
    
    private func calculateRelevance(query: String, title: String, artist: String?, album: String?) -> Double {
        let queryLower = query.lowercased()
        let titleLower = title.lowercased()
        let artistLower = artist?.lowercased() ?? ""
        let albumLower = album?.lowercased() ?? ""
        
        var score: Double = 0.0
        
        // Exact matches get highest priority
        if titleLower == queryLower {
            score += 100.0
        } else if artistLower == queryLower {
            score += 90.0
        } else if albumLower == queryLower {
            score += 80.0
        }
        
        // Starts with query
        if titleLower.hasPrefix(queryLower) {
            score += 50.0
        } else if artistLower.hasPrefix(queryLower) {
            score += 45.0
        } else if albumLower.hasPrefix(queryLower) {
            score += 40.0
        }
        
        // Contains query
        if titleLower.contains(queryLower) {
            score += 30.0
        } else if artistLower.contains(queryLower) {
            score += 25.0
        } else if albumLower.contains(queryLower) {
            score += 20.0
        }
        
        // Word boundary matches (for multi-word queries)
        let queryWords = queryLower.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        for word in queryWords {
            if titleLower.contains(word) {
                score += 10.0
            }
            if artistLower.contains(word) {
                score += 8.0
            }
            if albumLower.contains(word) {
                score += 6.0
            }
        }
        
        return score
    }
}

// MARK: - Array Extension for Deduplication

extension Array {
    func removingDuplicates<T: Hashable>(_ keyPath: KeyPath<Element, T>) -> [Element] {
        var seen = Set<T>()
        return filter { seen.insert($0[keyPath: keyPath]).inserted }
    }

    // Overload that accepts a closure comparator
    func removingDuplicates(_ isEquivalent: (Element, Element) -> Bool) -> [Element] {
        var result: [Element] = []
        for element in self {
            if !result.contains(where: { isEquivalent(element, $0) }) {
                result.append(element)
            }
        }
        return result
    }
}

// MARK: - Popular Content Models

struct PopularSong: Identifiable, Codable, Hashable {
    let id = UUID()
    let song: Song
    let listenCount: Int
    let uniqueListeners: Int
    let averageRating: Double
    let reviewCount: Int
    let friendsWhoListened: [Profile]
}

struct PopularAlbum: Identifiable, Codable, Hashable {
    let id = UUID()
    let album: Album
    let listenCount: Int
    let uniqueListeners: Int
    let averageRating: Double
    let reviewCount: Int
}

struct PopularSongDaily: Identifiable, Codable, Hashable {
    let id = UUID()
    let song: Song
    let friendsWhoListened: [Profile] // Friends who listened to this song today
    let metricCount: Int
}

 
