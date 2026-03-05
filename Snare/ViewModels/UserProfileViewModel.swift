import SwiftUI

@MainActor
class UserProfileViewModel: ObservableObject, ProfileDataProviding {
    @Published var user: Profile?
    @Published var userFavorites: [UserFavorite] = []
    @Published var favoriteSongs: [UserFavorite] = []
    @Published var favoriteAlbums: [UserFavorite] = []
    @Published var favoriteArtists: [UserFavorite] = []
    @Published var listeningHistory: [ListeningHistory] = []
    @Published var listeningHistoryDisplay: [ListeningHistoryDisplayItem] = []
    @Published var platformConnections: [PlatformConnection] = []
    @Published var playlists: [Playlist] = []
    @Published var followers: [Profile] = []
    @Published var following: [Profile] = []
    @Published var relationshipStatus: RelationshipStatus = .notFollowing
    @Published var isLoading = false
    @Published var error: String?
    @Published var totalListeningHistoryCount: Int = 0
    
    // Sync status tracking
    @Published var isSyncing = false
    @Published var lastSyncDate: Date?
    @Published var syncStatus: String = "Ready to sync"
    
    // Enhanced listening history display
    @Published var songDisplayItems: [SongDisplayItem] = []
    @Published var albumDisplayItems: [AlbumDisplayItem] = []
    @Published var artistDisplayItems: [ArtistDisplayItem] = []
    @Published var selectedTimePeriod: ListeningHistoryTimePeriod = .allTime
    @Published var selectedContentType: ListeningHistoryContentType = .songs
    
    // Reply count
    @Published var replyCount: Int = 0
    // Cached review count (for instant UI before favorites load)
    @Published var cachedReviewCount: Int = 0
    // Summary-based playlists count for quick tab numbers
    @Published var summaryPlaylistsCount: Int = 0
    
    private var userID: UUID?
    private let profileService = ProfileService.shared
    private let relationshipService = RelationshipService.shared
    private let supabaseService = SupabaseService.shared
    private let unifiedReviewService = UnifiedReviewService.shared
    private let platformConnectionService = PlatformConnectionService.shared
    private lazy var musicServiceManager = MusicServiceManager.shared
    
    // Make userID accessible for external use
    var currentUserID: UUID? {
        return userID
    }
    
    // Enhanced caching with different durations
    private var lastDataFetch: [String: Date] = [:]
    private let cacheDurations: [String: TimeInterval] = [
        "profile": 1800,        // 30 minutes
        "favorites": 900,       // 15 minutes
        "followers": 600,       // 10 minutes
        "history": 300,         // 5 minutes
        "reviews": 600,         // 10 minutes
        "playlists": 1800,      // 30 minutes
        "connections": 3600     // 1 hour
    ]
    
    // Performance tracking
    private var performanceMetrics: [String: TimeInterval] = [:]
    
    // Task management to prevent duplicate execution
    private var loadDataTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    
    // Track if data has been loaded to avoid unnecessary re-fetching
    private var hasLoadedProfile = false
    private var hasLoadedFavorites = false
    private var hasLoadedFollowerInfo = false
    private var observerTokens: [NSObjectProtocol] = []

    init() {
        setupNotificationObservers()
    }

    deinit {
        observerTokens.forEach { NotificationCenter.default.removeObserver($0) }
    }

    private func setupNotificationObservers() {
        observerTokens.append(
            NotificationCenter.default.addObserver(
                forName: NSNotification.Name("followerCountsChanged"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task {
                    await self?.refreshFollowerInfo()
                }
            }
        )
        observerTokens.append(
            NotificationCenter.default.addObserver(
                forName: .listeningHistoryDidChange,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task {
                    await self?.fetchListeningHistory()
                }
            }
        )
        observerTokens.append(
            NotificationCenter.default.addObserver(
                forName: .listeningHistorySynced,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task {
                    guard let self = self, let userID = self.userID else { return }
                    await self.fetchListeningHistory(for: userID)
                }
            }
        )
        observerTokens.append(
            NotificationCenter.default.addObserver(forName: .userProfileUpdated, object: nil, queue: .main) { [weak self] _ in
                guard let self = self else { return }
                Task {
                    await self.refreshProfileIfNeeded()
                }
            }
        )
    }

    /// Reloads the profile data quickly when notified of an update.
    private func refreshProfileIfNeeded() async {
        guard let displayedId = userID else { return }
        do {
            let refreshed = try await profileService.fetchUserProfile(userId: displayedId.uuidString)
            // Update only if something actually changed
            await MainActor.run {
                if refreshed != self.user {
                    self.user = refreshed
                }
            }
        } catch {
            // Silently ignore errors in background refresh
        }
    }
    
    func refreshFollowerInfo() async {
        guard let userID = userID else { return }
        
        do {
            async let followersTask = await relationshipService.fetchFollowers(for: userID)
            async let followingTask = await relationshipService.fetchFollowing(for: userID)
            
            let (fetchedFollowers, fetchedFollowing) = try await (followersTask, followingTask)
            
            await MainActor.run {
                self.followers = fetchedFollowers
                self.following = fetchedFollowing
            }
        } catch {
            print("[UserProfileViewModel] Error in refreshFollowerInfo: \(error)")
        }
    }

    func loadData(for userID: UUID, currentUserID: String) async {
        
        // Prevent multiple simultaneous fetches
        guard loadDataTask == nil else { 
            return 
        }
        
        loadDataTask = Task {
            await PerformanceTracker.time("UserProfileViewModel.loadData") {
                self.userID = userID
                let uidString = userID.uuidString
                // Hydrate counts from cache immediately to avoid initial 0 flicker
                if FeatureFlags.enableProfileSummary {
                    if let cached = ProfileSummaryService.shared.loadCachedSummary(for: uidString) {
                        self.totalListeningHistoryCount = cached.listens
                        self.cachedReviewCount = cached.reviews
                        self.replyCount = cached.replies
                        self.summaryPlaylistsCount = cached.playlists
                    }
                    // Live refresh of summary (atomic publish)
                    Task {
                        if let summary = await ProfileSummaryService.shared.refreshSummary(for: userID) {
                            await MainActor.run {
                                self.totalListeningHistoryCount = summary.listens
                                self.cachedReviewCount = summary.reviews
                                self.replyCount = summary.replies
                                self.summaryPlaylistsCount = summary.playlists
                                // Persist legacy keys for compatibility with existing UI
                                CacheService.shared.save(object: summary.listens, for: "user_listen_count_\(uidString)")
                                CacheService.shared.save(object: summary.reviews, for: "user_review_count_\(uidString)")
                                CacheService.shared.save(object: summary.replies, for: "user_reply_count_\(uidString)")
                            }
                        }
                    }
                }
                if let cachedListens: Int = CacheService.shared.load(type: Int.self, for: "user_listen_count_\(uidString)") {
                    print("[UserProfileVM] Cache hit listens for user=\(uidString): \(cachedListens)")
                    self.totalListeningHistoryCount = cachedListens
                }
                if let cachedReplies: Int = CacheService.shared.load(type: Int.self, for: "user_reply_count_\(uidString)") {
                    print("[UserProfileVM] Cache hit replies for user=\(uidString): \(cachedReplies)")
                    self.replyCount = cachedReplies
                }
                if let cachedReviews: Int = CacheService.shared.load(type: Int.self, for: "user_review_count_\(uidString)") {
                    print("[UserProfileVM] Cache hit reviews for user=\(uidString): \(cachedReviews)")
                    self.cachedReviewCount = cachedReviews
                }
                
                // Check if listening history is already cached to avoid unnecessary loading state
                let cacheKey = "\(userID.uuidString)_25_0" // Default limit and offset used in preloading
                let hasListeningHistoryCache = await supabaseService.hasListeningHistoryCache(for: cacheKey)
                
                // Only show loading if we don't have cached data
                self.isLoading = !hasListeningHistoryCache
                self.error = nil
                
                let startTime = Date()

                do {
                    // Keep cached profile to allow instant header display while refreshing in background

                    // Convert currentUserID string to UUID for relationship status check
                    guard let currentUserUUID = UUID(uuidString: currentUserID) else {
                        throw NSError(domain: "UserProfileViewModel", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid current user ID"])
                    }

                    // Phase 1 – minimal data needed to calculate privacy / relationship
                    async let userProfileTask = profileService.fetchUserProfile(userId: userID.uuidString, currentUserId: currentUserUUID)
                    // Bypass cache so newly-accepted relationships reflect immediately
                    async let relationshipStatusTask = await relationshipService.getRelationshipStatusFresh(for: userID, currentUserId: currentUserUUID)

                    let profile = try await userProfileTask
                    let status = try await relationshipStatusTask


                    // Update published properties from phase 1
                    self.user = profile
                    self.relationshipStatus = status
                    self.lastDataFetch["profile"] = Date()
                    
                    // Save profile to cache for faster subsequent loads
                    CacheService.shared.save(object: profile, for: "user_profile_\(userID.uuidString)")
                    
                    // Preload the avatar image if available for faster display
                    if let avatarUrl = profile.avatarURL, !avatarUrl.isEmpty {

                    }

                    // Determine if viewer can see full content
                    let isPrivate = profile.privacy_settings?.is_private_account ?? false
                    let canViewProfile = !isPrivate || status == .following || status == .isSelf

                    // Phase 2 – data that is always safe to expose (followers / following counts)
                    async let followersListTask = profileService.getFollowers(userId: userID, currentUserId: currentUserUUID)
                    async let followingListTask = profileService.getFollowing(userId: userID, currentUserId: currentUserUUID)

                    self.followers = try await followersListTask
                    self.following = try await followingListTask
                    self.lastDataFetch["followers"] = Date()

                    // Phase 3 – heavy / private data fetched only if viewer is allowed
                    if canViewProfile {
                        async let favoritesTask: Void = self.fetchUserFavorites(for: userID)
                        async let historyTask: Void = self.fetchListeningHistory(for: userID)
                        async let connectionsTask: Void = self.fetchPlatformConnections(for: userID)
                        async let playlistsTask: Void = self.fetchPlaylists(for: userID)
                        async let replyCountTask: Void = self.fetchReplyCount(for: userID)

                        // Await all parallel tasks
                        _ = await (favoritesTask, historyTask, connectionsTask, playlistsTask, replyCountTask)
                        
                        // Force UI update after platform connections are loaded
                        await MainActor.run {
                            self.objectWillChange.send()
                        }
                        
                    } else {
                        // Ensure sensitive collections are empty
                        self.userFavorites = []
                        self.favoriteSongs = []
                        self.favoriteAlbums = []
                        self.favoriteArtists = []
                        self.listeningHistory = []
                        self.totalListeningHistoryCount = 0
                        self.songDisplayItems = []
                        self.albumDisplayItems = []
                        self.artistDisplayItems = []
                        self.playlists = []
                        self.replyCount = 0
                        self.platformConnections = []
                    }
                    
                    let loadTime = Date().timeIntervalSince(startTime)
                    performanceMetrics["user_profile_load"] = loadTime
                    
                } catch let fetchError {
                    self.error = "Failed to load profile: \(fetchError.localizedDescription)"
                }

                self.isLoading = false
                loadDataTask = nil
            }
        }
        
        await loadDataTask?.value
    }

    func followUser(targetUserID: UUID) async {
        do {
            try await relationshipService.follow(userId: targetUserID)
            let newStatus = try await relationshipService.getRelationshipStatus(for: targetUserID)
            await MainActor.run {
                self.relationshipStatus = newStatus
            }
        } catch {
            self.error = "Error following user: \(error.localizedDescription)"
        }
    }

    func unfollowUser(targetUserID: UUID) async {
        do {
            try await relationshipService.unfollow(userId: targetUserID)
            self.relationshipStatus = .notFollowing
        } catch let unfollowError {
            self.error = "Error unfollowing user: \(unfollowError.localizedDescription)"
        }
    }
    
    func loadRelationshipStatus(for userID: UUID) async {
        guard let currentUserID = self.currentUserID else { return }
        
        do {
            // Bypass cache to reflect immediate accept/decline state
            let status = try await relationshipService.getRelationshipStatusFresh(for: userID, currentUserId: currentUserID)
            await MainActor.run {
                self.relationshipStatus = status
            }
        } catch {
        }
    }
    
    // MARK: - Data Fetching Methods
    
    func fetchUserFavorites(for userID: UUID) async {
        do {
            let favorites = try await unifiedReviewService.fetchUserReviewsExcludingDiscoveries(
                userId: userID.uuidString,
                limit: 500 // A reasonable limit
            )
            
            // This now includes all item types with a review or rating
            self.userFavorites = favorites.sorted { $0.createdAt > $1.createdAt }
            
            // Also update the specific favorite types if needed elsewhere
            self.favoriteSongs = self.userFavorites.filter { $0.itemType == "song" }
            self.favoriteAlbums = self.userFavorites.filter { $0.itemType == "album" }
            self.favoriteArtists = self.userFavorites.filter { $0.itemType == "artist" }

            // Save review count to cache for instant hydration next load
            let count = self.userFavorites.count
            self.cachedReviewCount = count
            CacheService.shared.save(object: count, for: "user_review_count_\(userID.uuidString)")
            print("[UserProfileVM] Saved reviewCount=\(count) to cache for user=\(userID.uuidString)")
            
        } catch {
            // Improved error logging

            self.error = "Failed to load favorites: \(error.localizedDescription)"
        }
    }
    
    func fetchListeningHistory(for userID: UUID) async {
        do {
            // First, check if the user has listening activity privacy enabled
            guard let user = self.user else {
                self.error = "User profile not available"

                return
            }
            
            // Check privacy settings - if show_listening_activity is false, don't show any history
            if let privacySettings = user.privacy_settings,
               !(privacySettings.show_listening_activity ?? true) {
                // User has disabled listening activity visibility

                await MainActor.run {
                    self.listeningHistory = []
                    self.totalListeningHistoryCount = 0
                    self.songDisplayItems = []
                    self.artistDisplayItems = []
                    self.albumDisplayItems = []
                }
                return
            }
            
            // Note: For viewing other users' profiles, we don't check the current user's listening history setting
            // The privacy check above (show_listening_activity) is sufficient to determine if we should show the data
            
            // Get the actual total count from the database
            let totalCount = try await supabaseService.getListeningHistoryCount(userId: userID)
            self.totalListeningHistoryCount = totalCount
            CacheService.shared.save(object: totalCount, for: "user_listen_count_\(userID.uuidString)")
            print("[UserProfileVM] Saved listenCount=\(totalCount) to cache for user=\(userID.uuidString)")
            
            // Get recent history for display (reduced for performance/UI)
            let historyLimit = 100
            print("🟦 UserProfileViewModel: Fetching listening history with limit \(historyLimit) for user \(userID)")
            let history = try await supabaseService.fetchListeningHistory(userId: userID, limit: historyLimit)
            print("🟦 UserProfileViewModel: Fetched \(history.count) songs from database")
            self.listeningHistory = history
            

            
            // Create song display items only (artists now come from RPC)
            updateSongDisplayItems()
            
            // Use the same RPC function as ProfileViewModel for top artists
            await fetchTopArtistsFromRPC(for: userID)
            await fetchAggregatedTopAlbums(for: userID)
        } catch {

            self.error = "Failed to load listening history: \(error.localizedDescription)"
        }
    }
    
    private func fetchTopArtistsFromRPC(for userID: UUID) async {
        do {
            // Use the same RPC function as ProfileViewModel
            let topArtists = try await ListeningStatsService.shared.getTopArtists(userId: userID.uuidString, limit: 50)
            
            if topArtists.isEmpty && !self.listeningHistory.isEmpty {
                // Fallback: manually process listening history to get top artists
                await createTopArtistsFromListeningHistory()
            } else {
                await MainActor.run {
                    self.artistDisplayItems = topArtists.map { artistWithPlays in
                        ArtistDisplayItem(
                            id: UUID(),
                            artistName: artistWithPlays.artistDisplay,
                            playCount: artistWithPlays.playCount,
                            lastPlayed: Date(), // Placeholder, as this data is not available from RPC
                            topSong: "", // Placeholder, as this data is not available from RPC
                            sources: [] // Placeholder, as this data is not available from RPC
                        )
                    }
                }
            }
        } catch {
            // Fallback: manually process listening history to get top artists
            await createTopArtistsFromListeningHistory()
        }
    }
    
    private func createTopArtistsFromListeningHistory() async {
        // Group listening history by artist and count plays
        var artistPlayCounts: [String: Int] = [:]
        var artistLastPlayed: [String: Date] = [:]
        
        for entry in self.listeningHistory {
            if let song = entry.song {
                let artist = song.artist
                artistPlayCounts[artist, default: 0] += 1
                
                // Track the most recent play for each artist
                if let lastPlayed = artistLastPlayed[artist] {
                    if entry.timestamp > lastPlayed {
                        artistLastPlayed[artist] = entry.timestamp
                    }
                } else {
                    artistLastPlayed[artist] = entry.timestamp
                }
            }
        }
        
        // Convert to ArtistDisplayItems, sorted by play count
        let sortedArtists = artistPlayCounts.sorted { $0.value > $1.value }
        
        await MainActor.run {
            self.artistDisplayItems = sortedArtists.prefix(50).map { artist, playCount in
                ArtistDisplayItem(
                    id: UUID(),
                    artistName: artist,
                    playCount: playCount,
                    lastPlayed: artistLastPlayed[artist] ?? Date(),
                    topSong: "", // We could find the top song for each artist if needed
                    sources: Set(["listening_history"])
                )
            }
        }
    }
    
    private func fetchAggregatedTopAlbums(for userID: UUID) async {
        do {
            let topAlbums = try await ListeningStatsService.shared.getTopAlbums(userId: userID.uuidString, limit: 50)
            let items = topAlbums.map { albumWithPlays in
                AlbumDisplayItem(
                    id: UUID(),
                    albumName: albumWithPlays.albumDisplay,
                    artistName: albumWithPlays.artistDisplay,
                    playCount: albumWithPlays.playCount,
                    lastPlayed: Date(), // Placeholder
                    albumArtUrl: albumWithPlays.artworkUrl,
                    sources: Set(["aggregated"]) // Placeholder
                )
            }
            await MainActor.run {
                self.albumDisplayItems = items
            }
        } catch {
            await MainActor.run {
                self.albumDisplayItems = []
            }
        }
    }

    // Conformance to ListeningHistoryViewModelProtocol
    func fetchListeningHistory() async {
        guard let userID = self.userID else {
            self.error = "User ID not set for fetching listening history."
            return
        }
        
        // Clear cache before fetching new data
        SupabaseService.shared.clearListeningHistoryCache(for: userID)
        
        await fetchListeningHistory(for: userID)
    }
    

    
    /// Refresh data with sync
    func refreshDataWithSync() async {
        guard let userID = self.userID else { return }
        
        // Trigger sync first
        await musicServiceManager.syncAllPlatforms()
        
        // Clear cache and reload data
        SupabaseService.shared.clearListeningHistoryCache(for: userID)
        await fetchListeningHistory(for: userID)
    }

    func fetchPlatformConnections(for userID: UUID) async {
        do {
            // First check if there are any connections at all (active or inactive)
            let allConnections = try await supabaseService.fetchAllPlatformConnections(userId: userID)
            
            // Then fetch only active connections
            let connections = try await supabaseService.fetchPlatformConnections(userId: userID)
            
            await MainActor.run {
                self.platformConnections = connections
            }
        } catch {
            await MainActor.run {
                self.platformConnections = []
            }
        }
    }
    
    /// Force refresh platform connections by clearing any cached data
    func forceRefreshPlatformConnections(for userID: UUID) async {
        // Clear any cached data first
        await MainActor.run {
            self.platformConnections = []
        }
        
        // Then fetch fresh data
        await fetchPlatformConnections(for: userID)
    }
    
    func fetchPlaylists(for userID: UUID) async {
        do {
            // Fetch user's selected playlists from the database
            let userPlaylistService = UserPlaylistService.shared
            let fetchedPlaylists = try await userPlaylistService.fetchUserPlaylists(for: userID.uuidString)
            
            await MainActor.run {
                self.playlists = fetchedPlaylists
            }
        } catch {
            await MainActor.run {
                self.playlists = []
            }
        }
    }

    func fetchReplyCount(for userID: UUID) async {
        do {
            // Get all 4 types of content shown in RepliesView
            async let commentCount = ReviewCommentService.shared.getAllUserCommentCount(userId: userID)
            async let repostCount = RepostService.shared.getUserRepostCount(userId: userID)
            async let reviewCount = SupabaseService.shared.getUserFavoriteCount(userId: userID)
            async let discoveryCount = SupabaseService.shared.getUserDiscoveryCount(userId: userID)
            
            let (comments, reposts, reviews, discoveries) = try await (commentCount, repostCount, reviewCount, discoveryCount)
            let totalCount = comments + reposts + reviews + discoveries
            
            await MainActor.run {
                self.replyCount = totalCount
                // Persist both reply count and review count
                CacheService.shared.save(object: totalCount, for: "user_reply_count_\(userID.uuidString)")
                CacheService.shared.save(object: reviews, for: "user_review_count_\(userID.uuidString)")
                self.cachedReviewCount = max(self.cachedReviewCount, reviews)
                print("[UserProfileVM] Saved replyCount=\(totalCount), reviewCount=\(reviews) to cache for user=\(userID.uuidString)")
            }
        } catch {
            // Silently fail
        }
    }
    
    func fetchReview(byId reviewId: String) async -> UserFavorite? {
        guard let reviewIdUUID = UUID(uuidString: reviewId) else { return nil }
        return try? await unifiedReviewService.fetchReviewById(reviewIdUUID)
    }
    
    // MARK: - Force Refresh Methods
    
    /// Force refresh listening history with platform sync
    func forceRefreshListeningHistory() async {
        guard let userID = self.userID else {
            self.error = "User ID not set for force refresh"
            return
        }
        
        await MainActor.run {
            self.isSyncing = true
            self.syncStatus = "Syncing..."
        }
        
        // Clear cache
        SupabaseService.shared.clearListeningHistoryCache(for: userID)
        
        // Sync platforms
        await musicServiceManager.syncAllPlatforms()
        
        // Reload data
        print("🟦 UserProfileViewModel: forceRefreshListeningHistory - reloading data after sync")
        await fetchListeningHistory(for: userID)
        print("🟦 UserProfileViewModel: forceRefreshListeningHistory - reload complete, now have \(self.listeningHistory.count) songs")
        
        await MainActor.run {
            self.isSyncing = false
            self.syncStatus = "Ready to sync"
            self.lastSyncDate = Date()
        }
    }
    
    /// Force refresh all data with platform sync
    func forceRefreshAll() async {
        guard let userID = self.userID else {
            self.error = "User ID not set for force refresh"
            return
        }
        
        // Clear all caches
        SupabaseService.shared.clearListeningHistoryCache(for: userID)
        CacheService.shared.remove(for: "user_profile_\(userID.uuidString)")
        
        // Reset loading states
        await MainActor.run {
            self.hasLoadedProfile = false
            self.hasLoadedFavorites = false
            self.hasLoadedFollowerInfo = false
        }
        
        // Trigger platform sync if user has connections
        if let currentUserID = try? await ProfileService.shared.getCurrentUserId() {
            
            do {
                let connections = try await supabaseService.fetchUserPlatformConnectionsAsync()
                let hasConnections = connections.contains { $0.isActive }
                
                if hasConnections {
                    await musicServiceManager.syncAllPlatforms()
                }
            } catch {

            }
        }
        
        // Reload all data
        if let currentUserID = try? await ProfileService.shared.getCurrentUserId() {
            await loadData(for: userID, currentUserID: currentUserID.uuidString)
        }
    }

    /// Manual platform sync without clearing data
    func manualPlatformSync() async {
        await MainActor.run {
            self.isSyncing = true
            self.syncStatus = "Syncing platforms..."
        }
        
        // Sync platforms
        await musicServiceManager.syncAllPlatforms()
        
        await MainActor.run {
            self.isSyncing = false
            self.syncStatus = "Ready to sync"
            self.lastSyncDate = Date()
        }
    }

    // MARK: - Data Processing Helpers
    
    func updateDisplayItems() {
        let filteredHistory = filterHistoryByTimePeriod(listeningHistory, period: selectedTimePeriod)
        
        songDisplayItems = createSongDisplayItems(from: filteredHistory)
        // Don't update artistDisplayItems here anymore - they come from RPC
    }
    
    private func updateSongDisplayItems() {
        songDisplayItems = createSongDisplayItems(from: listeningHistory)
    }

    func updateSelectedFilters(timePeriod: ListeningHistoryTimePeriod?, contentType: ListeningHistoryContentType?) {
        if let timePeriod = timePeriod {
            self.selectedTimePeriod = timePeriod
        }
        if let contentType = contentType {
            self.selectedContentType = contentType
        }
        self.updateDisplayItems()
    }
    
    private func filterHistoryByTimePeriod(_ history: [ListeningHistory], period: ListeningHistoryTimePeriod) -> [ListeningHistory] {
        let now = Date()
        let calendar = Calendar.current
        
        let startDate: Date
        switch period {
        case .allTime:
            return history // No filtering needed
        case .sevenDays:
            startDate = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        case .thirtyDays:
            startDate = calendar.date(byAdding: .day, value: -30, to: now) ?? now
        case .ninetyDays:
            startDate = calendar.date(byAdding: .day, value: -90, to: now) ?? now
        case .lastYear:
            startDate = calendar.date(byAdding: .year, value: -1, to: now) ?? now
        }
        
        return history.filter { $0.timestamp >= startDate }
    }
    
    private func createSongDisplayItems(from history: [ListeningHistory]) -> [SongDisplayItem] {
        // Filter out entries with nil songs and group by song ID
        let validHistory = history.compactMap { entry -> (Song, ListeningHistory)? in
            guard let song = entry.song else { return nil }
            return (song, entry)
        }
        
        let groupedBySong = Dictionary(grouping: validHistory, by: { $0.0.id })
        return groupedBySong.compactMap { (songID, songHistories) -> SongDisplayItem? in
            guard let firstHistory = songHistories.first else { return nil }
            let song = firstHistory.0
            let totalPlays = songHistories.count
            let lastPlayed = songHistories.max(by: { $0.1.timestamp < $1.1.timestamp })?.1.timestamp ?? Date()
            let sources = Set(songHistories.map { $0.1.source })
            
            return SongDisplayItem(
                id: songID,
                song: song,
                playCount: totalPlays,
                lastPlayed: lastPlayed,
                sources: sources
            )
        }.sorted(by: { $0.playCount > $1.playCount })
    }
    
    private func createAlbumDisplayItems(from history: [ListeningHistory]) -> [AlbumDisplayItem] {
        // Filter out entries with nil songs and group by album name and artist
        let validHistory = history.compactMap { entry -> (Song, ListeningHistory)? in
            guard let song = entry.song else { return nil }
            return (song, entry)
        }
        
        let groupedByAlbum = Dictionary(grouping: validHistory, by: { "\($0.0.album)-\($0.0.artist)" })
        
        return groupedByAlbum.compactMap { (albumKey, songHistories) -> AlbumDisplayItem? in
            guard let firstHistory = songHistories.first else { return nil }
            let song = firstHistory.0
            
            return AlbumDisplayItem(
                id: UUID(),
                albumName: song.album,
                artistName: song.artist,
                playCount: songHistories.count,
                lastPlayed: songHistories.max(by: { $0.1.timestamp < $1.1.timestamp })?.1.timestamp ?? Date(),
                albumArtUrl: song.albumArtUrl,
                sources: Set(songHistories.map { $0.1.source })
            )
        }.sorted(by: { $0.playCount > $1.playCount })
    }
    
    private func createArtistDisplayItems(from history: [ListeningHistory]) -> [ArtistDisplayItem] {
        // Filter out entries with nil songs and group by artist name
        let validHistory = history.compactMap { entry -> (Song, ListeningHistory)? in
            guard let song = entry.song else { return nil }
            return (song, entry)
        }
        
        let groupedByArtist = Dictionary(grouping: validHistory, by: { $0.0.artist })
        
        return groupedByArtist.map { (artistName, songHistories) -> ArtistDisplayItem in
            let totalPlays = songHistories.count
            let lastPlayed = songHistories.max(by: { $0.1.timestamp < $1.1.timestamp })?.1.timestamp ?? Date()
            let sources = Set(songHistories.map { $0.1.source })
            
            // Find the most played song for this artist
            let songCounts = Dictionary(grouping: songHistories, by: { $0.0.id })
                .mapValues { $0.count }
            let mostPlayedSongID = songCounts.max(by: { $0.value < $1.value })?.key
            let topSong = songHistories.first(where: { $0.0.id == mostPlayedSongID })?.0
            
            return ArtistDisplayItem(
                id: UUID(),
                artistName: artistName,
                playCount: totalPlays,
                lastPlayed: lastPlayed,
                topSong: topSong?.title ?? "",
                sources: sources
            )
        }.sorted(by: { $0.playCount > $1.playCount })
    }
    
    func cacheFollowing(users: [Profile]) async {
        let userUUIDs = users.compactMap { UUID(uuidString: $0.id) }
        _ = try? await relationshipService.getRelationshipStatuses(for: userUUIDs)
    }
    
    func cacheFollowers(users: [Profile]) async {
        let userUUIDs = users.compactMap { UUID(uuidString: $0.id) }
        _ = try? await relationshipService.getRelationshipStatuses(for: userUUIDs)
    }
    
    /// Check platform connection status for better user feedback
    func checkPlatformConnectionStatus() async -> (hasConnections: Bool, connectionDetails: String) {
        do {
            let connections = try await supabaseService.fetchUserPlatformConnectionsAsync()
            let activeConnections = connections.filter { $0.isActive }
            
            if activeConnections.isEmpty {
                return (false, "No music platforms connected")
            }
            
            let platformNames = activeConnections.compactMap { connection -> String? in
                guard let platform = connection.platform else { return nil }
                let status = connection.status == "active" ? "✓" : "⚠️"
                return "\(status) \(platform.name)"
            }
            
            let details = platformNames.joined(separator: "\n")
            return (true, details)
        } catch {
            return (false, "Error checking connections: \(error.localizedDescription)")
        }
    }
    
    /// Check if listening history is enabled in user settings
    func isListeningHistoryEnabled() -> Bool {
        if UserDefaults.standard.object(forKey: "enableListeningHistory") == nil {
            // Default to true if the key has never been set
            return true
        }
        return UserDefaults.standard.bool(forKey: "enableListeningHistory")
    }
    
    /// Get detailed sync information for debugging
    func getSyncDebugInfo() async -> String {
        var info = "Sync Debug Information:\n"
        
        // Check platform connections
        let (hasConnections, connectionDetails) = await checkPlatformConnectionStatus()
        info += "Platform Connections: \(hasConnections ? "Yes" : "No")\n"
        info += "Details: \(connectionDetails)\n"
        
        // Check privacy settings
        if let user = self.user,
           let privacySettings = user.privacy_settings {
            info += "Privacy Settings:\n"
            info += "- Show Listening Activity: \(privacySettings.show_listening_activity ?? true)\n"
            info += "- Private Account: \(privacySettings.is_private_account ?? false)\n"
        }
        
        // Check listening history settings
        info += "Listening History Settings:\n"
        info += "- User Enabled: \(isListeningHistoryEnabled())\n"
        
        // Check last sync
        if let lastSync = self.lastSyncDate {
            info += "Last Sync: \(lastSync)\n"
        }
        
        // Check listening history count
        info += "Current History Count: \(self.totalListeningHistoryCount)\n"
        
        // Check if user ID is set
        if let userID = self.userID {
            info += "User ID: \(userID.uuidString)\n"
        } else {
            info += "User ID: Not set\n"
        }
        
        return info
    }
}
