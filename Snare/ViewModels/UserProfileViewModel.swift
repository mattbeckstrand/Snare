import SwiftUI

@MainActor
class UserProfileViewModel: ObservableObject, ListeningHistoryViewModelProtocol {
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
    
    // Enhanced listening history display
    @Published var songDisplayItems: [SongDisplayItem] = []
    @Published var albumDisplayItems: [AlbumDisplayItem] = []
    @Published var artistDisplayItems: [ArtistDisplayItem] = []
    @Published var selectedTimePeriod: ListeningHistoryTimePeriod = .allTime
    @Published var selectedContentType: ListeningHistoryContentType = .songs
    
    // Reply count
    @Published var replyCount: Int = 0
    
    private var userID: UUID?
    private let profileService = ProfileService.shared
    private let relationshipService = RelationshipService.shared
    private let supabaseService = SupabaseService.shared
    private let unifiedReviewService = UnifiedReviewService.shared
    private let platformConnectionService = PlatformConnectionService.shared
    private lazy var musicServiceManager = MusicServiceManager.shared
    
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
    
    init() {
        setupNotificationObservers()
    }
    
    private func setupNotificationObservers() {
        // Listen for follower count changes to refresh follower info
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("followerCountsChanged"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task {
                await self?.refreshFollowerInfo()
            }
        }

        // Listen for current user's profile updates (e.g., avatar change)
        NotificationCenter.default.addObserver(forName: .userProfileUpdated, object: nil, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            Task {
                await self.refreshProfileIfNeeded()
            }
        }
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
            print("[UserProfileViewModel] Failed to refresh profile after update: \(error)")
        }
    }
    
    func refreshFollowerInfo() async {
        guard let userID = userID else { return }
        
        do {
            async let followersTask = relationshipService.fetchFollowers(for: userID)
            async let followingTask = relationshipService.fetchFollowing(for: userID)
            
            let (fetchedFollowers, fetchedFollowing) = try await (followersTask, followingTask)
            
            await MainActor.run {
                self.followers = fetchedFollowers
                self.following = fetchedFollowing
            }
        } catch {
            print("Error refreshing follower info: \(error)")
        }
    }
    
    // Public getter for userID
    var currentUserID: UUID? {
        return userID
    }

    func loadData(for userID: UUID, currentUserID: String) async {
        print("👤 [UserProfileViewModel] loadData called - userID: \(userID), currentUserID: \(currentUserID)")
        
        // Prevent multiple simultaneous fetches
        guard loadDataTask == nil else { 
            print("👤 [UserProfileViewModel] Load data task already in progress, skipping")
            return 
        }
        
        loadDataTask = Task {
            await PerformanceTracker.time("UserProfileViewModel.loadData") {
                self.userID = userID
                self.isLoading = true
                self.error = nil
                
                let startTime = Date()

                do {
                    // Clear cached profile to ensure we fetch freshest data (handles avatar changes)
                    CacheService.shared.remove(for: "user_profile_\(userID.uuidString)")

                    // Convert currentUserID string to UUID for relationship status check
                    guard let currentUserUUID = UUID(uuidString: currentUserID) else {
                        throw NSError(domain: "UserProfileViewModel", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid current user ID"])
                    }

                    // Phase 1 – minimal data needed to calculate privacy / relationship
                    async let userProfileTask = profileService.fetchUserProfile(userId: userID.uuidString, currentUserId: currentUserUUID)
                    async let relationshipStatusTask = relationshipService.getRelationshipStatus(for: userID, currentUserId: currentUserUUID)

                    let profile = try await userProfileTask
                    let status = try await relationshipStatusTask

                    print("👤 [UserProfileViewModel] Loaded profile: \(profile.display_name ?? profile.username ?? "Unknown") (ID: \(profile.id))")
                    print("👤 [UserProfileViewModel] Relationship status: \(status)")

                    // Update published properties from phase 1
                    self.user = profile
                    self.relationshipStatus = status
                    self.lastDataFetch["profile"] = Date()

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
                    print("🚀 [UserProfileViewModel] Profile data loaded in \(loadTime)s")
                    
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
        print("🔍 [UserProfileViewModel] followUser called for target user: \(targetUserID)")
        
        do {
            // Get the current user's privacy setting (the person doing the following)
            let currentUserId = try await relationshipService.client.auth.user().id
            let currentUserProfile: [Profile] = try await relationshipService.client
                .from("profiles")
                .select()
                .eq("id", value: currentUserId.uuidString)
                .limit(1)
                .execute()
                .value
            
            let isPrivate = currentUserProfile.first?.privacy_settings?.is_private_account ?? false
            print("🔍 [UserProfileViewModel] Current user privacy setting: \(isPrivate)")
            
            try await relationshipService.follow(userId: targetUserID, isPrivate: isPrivate)
            
            // The relationship status will be determined by the RelationshipService based on target user's privacy
            // We need to fetch the actual relationship status after the follow
            let relationshipStatus = try await relationshipService.getRelationshipStatus(for: targetUserID)
            
            await MainActor.run {
                self.relationshipStatus = relationshipStatus
            }
        } catch let followError {
            self.error = "Error following user: \(followError.localizedDescription)"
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
            let status = try await relationshipService.getRelationshipStatus(for: userID, currentUserId: currentUserID)
            await MainActor.run {
                self.relationshipStatus = status
            }
        } catch {
            print("Error loading relationship status: \(error)")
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
            
        } catch {
            // Silently fail for now, or set a specific error property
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
                print("[DEBUG] UserProfileViewModel: Listening activity is disabled for user \(userID)")
                return
            }
            
            // Check if listening history is enabled for the current user
            let enableHistory: Bool = {
                if UserDefaults.standard.object(forKey: "enableListeningHistory") == nil {
                    return true
                }
                return UserDefaults.standard.bool(forKey: "enableListeningHistory")
            }()
            
            // If listening history is disabled, don't show any history
            if !enableHistory {
                await MainActor.run {
                    self.listeningHistory = []
                    self.totalListeningHistoryCount = 0
                    self.songDisplayItems = []
                    self.artistDisplayItems = []
                    self.albumDisplayItems = []
                }
                print("[DEBUG] UserProfileViewModel: Listening history is disabled for current user")
                return
            }
            
            // Get the actual total count from the database
            let totalCount = try await supabaseService.getListeningHistoryCount(userId: userID)
            self.totalListeningHistoryCount = totalCount
            
            // Get recent history for display
            let history = try await supabaseService.fetchListeningHistory(userId: userID, limit: 1000)
            self.listeningHistory = history
            
            print("[DEBUG] UserProfileViewModel: Total listening history count: \(totalCount), Recent history items: \(history.count)")
            
            // Create song display items only (artists now come from RPC)
            updateSongDisplayItems()
            
            // Use the same RPC function as ProfileViewModel for top artists
            await fetchTopArtistsFromRPC(for: userID)
            await fetchAggregatedTopAlbums(for: userID)
        } catch {
            self.error = "Failed to load listening history: \(error.localizedDescription)"
            print("[DEBUG] UserProfileViewModel: Error fetching listening history: \(error)")
        }
    }
    
    private func fetchTopArtistsFromRPC(for userID: UUID) async {
        do {
            // Use the same RPC function as ProfileViewModel
            let topArtists = try await ListeningStatsService.shared.getTopArtists(userId: userID.uuidString, limit: 50)
            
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
        } catch {
            print("[UserProfileViewModel] Error fetching top artists from RPC: \(error.localizedDescription)")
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
            print("[UserProfileViewModel] Error fetching aggregated top albums: \(error.localizedDescription)")
        }
    }

    // Conformance to ListeningHistoryViewModelProtocol
    func fetchListeningHistory() async {
        guard let userID = self.userID else {
            self.error = "User ID not set for fetching listening history."
            return
        }
        await fetchListeningHistory(for: userID)
    }

    func fetchPlatformConnections(for userID: UUID) async {
        do {
            print("[DEBUG] UserProfileViewModel: Fetching platform connections for user \(userID)")
            
            // First check if there are any connections at all (active or inactive)
            let allConnections = try await supabaseService.fetchAllPlatformConnections(userId: userID)
            print("[DEBUG] UserProfileViewModel: Found \(allConnections.count) total platform connections (active and inactive)")
            
            for connection in allConnections {
                print("[DEBUG] All Platform connection: \(connection.platformId) - Platform: \(connection.platform?.name ?? "nil") - IsActive: \(connection.isActive)")
            }
            
            // Then fetch only active connections
            let connections = try await supabaseService.fetchPlatformConnections(userId: userID)
            print("[DEBUG] UserProfileViewModel: Fetched \(connections.count) active platform connections for user \(userID)")
            
            await MainActor.run {
                self.platformConnections = connections
            }
            
            if connections.isEmpty {
                print("[DEBUG] UserProfileViewModel: No active platform connections found for user \(userID)")
            } else {
                for connection in connections {
                    print("[DEBUG] Active Platform connection: \(connection.platformId) - Platform: \(connection.platform?.name ?? "nil") - IsActive: \(connection.isActive)")
                }
            }
        } catch {
            print("[DEBUG] UserProfileViewModel: Failed to fetch platform connections: \(error)")
            await MainActor.run {
                self.platformConnections = []
            }
        }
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
            print("[UserProfileViewModel] Error fetching playlists: \(error.localizedDescription)")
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
            }
        } catch {
            // Silently fail
        }
    }
    
    func fetchReview(byId reviewId: String) async -> UserFavorite? {
        guard let reviewIdUUID = UUID(uuidString: reviewId) else { return nil }
        return try? await unifiedReviewService.fetchReviewById(reviewIdUUID)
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
        return groupedBySong.map { (songID, songHistories) -> SongDisplayItem in
            let firstHistory = songHistories.first!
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
        
        return groupedByAlbum.map { (albumKey, songHistories) -> AlbumDisplayItem in
            let firstHistory = songHistories.first!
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
} 