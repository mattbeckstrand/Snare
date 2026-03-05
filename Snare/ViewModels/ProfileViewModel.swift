import Foundation
import SwiftUI
import Combine
import Kingfisher

// MARK: - Helper extension for splitting using NSRegularExpression
private extension NSRegularExpression {
    func split(_ string: String) -> [String] {
        let ns = string as NSString
        let fullRange = NSRange(location: 0, length: ns.length)
        var lastIndex = 0
        var parts: [String] = []
        for match in matches(in: string, options: [], range: fullRange) {
            let range = NSRange(location: lastIndex, length: match.range.location - lastIndex)
            if range.length > 0 {
                parts.append(ns.substring(with: range))
            }
            lastIndex = match.range.location + match.range.length
        }
        if lastIndex < ns.length {
            parts.append(ns.substring(from: lastIndex))
        }
        return parts
    }
}

struct FollowerInfo: Codable {
    let followers: [Profile]
    let following: [Profile]
}

@MainActor
class ProfileViewModel: ObservableObject, ProfileDataProviding {
    static let shared = ProfileViewModel()
    
    @Published var user: Profile?
    @Published var userActivities: [ListeningHistory]?
    @Published var platformConnections: [PlatformConnection] = []
    @Published var favoriteSongs: [Song] = []
    @Published var favoriteAlbums: [Album] = []
    @Published var favoriteArtists: [String] = []
    @Published var userFavorites: [UserFavorite] = []
    @Published var listeningHistory: [ListeningHistory] = []
    @Published var listeningHistoryDisplay: [ListeningHistoryDisplayItem] = []
    @Published var showingActivitySheet = false
    @Published var isLoading = false
    @Published var _error: Error?
    @Published var songSearchText: String = ""
    
    // Enhanced listening history display
    @Published var songDisplayItems: [SongDisplayItem] = []
    @Published var albumDisplayItems: [AlbumDisplayItem] = []
    @Published var artistDisplayItems: [ArtistDisplayItem] = []
    @Published var selectedTimePeriod: ListeningHistoryTimePeriod = .allTime
    @Published var selectedContentType: ListeningHistoryContentType = .songs
    @Published var totalListeningHistoryCount: Int = 0
    
    // Computed property to get error message string
    var error: String? {
        return _error?.localizedDescription
    }
    
    @Published var albumSearchText: String = ""
    @Published var artistSearchText: String = ""
    @Published var debouncedSongResults: [Song] = []
    @Published var debouncedAlbumResults: [Album] = []
    @Published var debouncedArtistResults: [String] = []
    @Published var isSearchingSongs = false
    @Published var isSearchingAlbums = false
    @Published var isSearchingArtists = false
    @Published var searchError: String?
    
    // Search active state for UI
    @Published var isSongSearchActive = false
    @Published var isAlbumSearchActive = false
    @Published var isArtistSearchActive = false
    
    @Published var followers: [Profile] = []
    @Published var following: [Profile] = []
    @Published var followerCount: Int = 0
    @Published var followingCount: Int = 0
    @Published var replyCount: Int = 0
    // Cached review count for instant hydration in UI
    @Published var cachedReviewCount: Int = 0
    // Summary-based counts (used for quick tab number rendering when enabled)
    @Published var summaryListensCount: Int = 0
    @Published var summaryReviewsCount: Int = 0
    @Published var summaryRepliesCount: Int = 0
    @Published var summaryPlaylistsCount: Int = 0
    
    // Playlist functionality
    @Published var playlists: [Playlist] = []
    @Published var isLoadingPlaylists = false
    @Published var playlistError: String?
    
    @Published var isLoadingTopArtists: Bool = true
    // Loading state for top albums
    @Published var isLoadingTopAlbums: Bool = true
    
    @AppStorage("colorSchemePreference") var colorSchemePreference: String = "dark" // "light" or "dark"
    
    let supabaseService: SupabaseService
    let profileService: ProfileService
    private let musicService: MusicService
    let cacheService: CacheService
    var cancellables = Set<AnyCancellable>()
    private var observerTokens: [NSObjectProtocol] = []
    var songSearchTask: Task<Void, Never>?
    var albumSearchTask: Task<Void, Never>?
    var artistSearchTask: Task<Void, Never>?

    // Track if data has been loaded to avoid unnecessary re-fetching
    private var hasLoadedProfile = false
    private var hasLoadedFavorites = false
    var hasLoadedFollowerInfo = false

    private let profileCacheKey = "profile_cache" // legacy; will be cleared on updates
    private let favoritesCacheKey = "favorites_cache"
    let followerInfoCacheKey = "follower_info_cache"
    let replyCountCacheKey = "reply_count_cache"
    let topArtistsCacheKey = "top_artists_cache"
    // Freshness tracking for top artists
    var lastTopArtistsFetch: Date? = nil
    let topArtistsTTL: TimeInterval = 300 // 5 minutes

    // MARK: - Top Albums caching & freshness
    let topAlbumsCacheKey = "top_albums_cache"
    var lastTopAlbumsFetch: Date? = nil
    let topAlbumsTTL: TimeInterval = 300 // 5 minutes
    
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

    /// Resolve the current user's UUID as early as possible from multiple sources so
    /// we can hydrate cached counts on first paint even if the session isn't hot yet.
    private func resolveCurrentUserUUID() async -> UUID? {
        // 1) Live session id if available
        if let sessionId = AuthService.shared.session?.user.id { return sessionId }
        // 2) Already-loaded profile in memory
        if let idString = self.user?.id, let uuid = UUID(uuidString: idString) { return uuid }
        // 3) Cached profile from disk
        if let cachedProfile: Profile = cacheService.load(type: Profile.self, for: profileCacheKey) {
            let idString = cachedProfile.id
            if let uuid = UUID(uuidString: idString) { return uuid }
        }
        // 4) SharedDataManager fallback (async)
        if let shared = await SharedDataManager.shared.getCurrentUserProfile() {
            let idString = shared.id
            if let uuid = UUID(uuidString: idString) { return uuid }
        }
        return nil
    }

    /// Lightweight background refresh that updates data without toggling `isLoading`.
    /// This avoids visible flicker when returning to the Profile tab.
    func refreshBackground() async {
        // Prevent multiple simultaneous refreshes
        guard refreshTask == nil else { return }

        refreshTask = Task {
            let resolvedUUID = await resolveCurrentUserUUID()
            if FeatureFlags.enableProfileSummary, let uid = resolvedUUID {
                if let cached = ProfileSummaryService.shared.loadCachedSummary(for: uid.uuidString) {
                    await MainActor.run {
                        // Update both legacy and summary counts
                        self.summaryListensCount = cached.listens
                        self.summaryReviewsCount = cached.reviews
                        self.summaryRepliesCount = cached.replies
                        self.summaryPlaylistsCount = cached.playlists
                        // Legacy compatibility
                        self.totalListeningHistoryCount = cached.listens
                        self.cachedReviewCount = cached.reviews
                        self.replyCount = cached.replies
                    }
                }
                // Fire-and-forget live refresh; apply atomically when ready
                Task {
                    if let summary = await ProfileSummaryService.shared.refreshSummary(for: uid) {
                        await MainActor.run {
                            // Update both legacy and summary counts
                            self.summaryListensCount = summary.listens
                            self.summaryReviewsCount = summary.reviews
                            self.summaryRepliesCount = summary.replies
                            self.summaryPlaylistsCount = summary.playlists
                            // Legacy compatibility
                            self.totalListeningHistoryCount = summary.listens
                            self.cachedReviewCount = summary.reviews
                            self.replyCount = summary.replies
                            // Persist legacy keys for compatibility
                            let idStr = uid.uuidString
                            CacheService.shared.save(object: summary.listens, for: "user_listen_count_\(idStr)")
                            CacheService.shared.save(object: summary.reviews, for: "user_review_count_\(idStr)")
                            CacheService.shared.save(object: summary.replies, for: "user_reply_count_\(idStr)")
                        }
                    }
                }
            }
            // Load cached counts immediately to prevent UI flicker
            if let uid = resolvedUUID?.uuidString {
                if let cachedListens: Int = cacheService.load(type: Int.self, for: "user_listen_count_\(uid)") {
                    print("[ProfileVM] Cache hit listens for current user=\(uid): \(cachedListens)")
                    await MainActor.run { self.totalListeningHistoryCount = cachedListens }
                }
                if let cachedReplies: Int = cacheService.load(type: Int.self, for: "user_reply_count_\(uid)") {
                    print("[ProfileVM] Cache hit replies for current user=\(uid): \(cachedReplies)")
                    await MainActor.run { self.replyCount = cachedReplies }
                }
                if let cachedReviews: Int = cacheService.load(type: Int.self, for: "user_review_count_\(uid)") {
                    print("[ProfileVM] Cache hit reviews for current user=\(uid): \(cachedReviews)")
                    await MainActor.run { self.cachedReviewCount = cachedReviews }
                }
            }
            
            // Skip if cached data is still fresh
            if canUseCachedData() {
                refreshTask = nil
                return
            }

            // Only refresh essential data, skip user favorites if already loaded
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    await self.fetchFollowerInfoOptimized()
                }
                
                group.addTask {
                    await self.fetchListeningHistoryOptimized()
                }
                
                group.addTask {
                    await self.fetchPlaylistsOptimized()
                }
                
                group.addTask {
                    await self.fetchReplyCountOptimized()
                }
                
                // Only fetch user favorites if not already loaded
                if !self.hasLoadedUserFavorites {
                    group.addTask {
                        await self.fetchUserFavoritesOptimized()
                    }
                }
            }
            
            self.lastDataFetch["profile"] = Date()
        }

        await refreshTask?.value
    }
    
    init() {
        self.supabaseService = SupabaseService.shared
        self.profileService = ProfileService.shared
        self.musicService = MusicService.shared
        self.cacheService = CacheService.shared
        
        // Note: Cached counts will be loaded in fetchData() where cache actually exists
        
        setupSearchDebouncing()
        setupNotificationObservers()
        
        // Preload critical data in background
        Task {
            await preloadCriticalData()
        }
    }
    
    
    /// Preload critical data for faster initial display
    private func preloadCriticalData() async {
        // Prefer shared manager profile if available
        if let sharedProfile = await SharedDataManager.shared.getCurrentUserProfile() {
            await MainActor.run { self.user = sharedProfile }
        } else if let cachedProfile: Profile = cacheService.load(type: Profile.self, for: profileCacheKey) {
            await MainActor.run { self.user = cachedProfile }
        }
        
        // Preload favorites from cache if available
        if let cachedFavorites: [Song] = cacheService.load(type: [Song].self, for: favoritesCacheKey) {
            await MainActor.run {
                self.favoriteSongs = cachedFavorites
            }
        }
        // Note: Counts are now loaded synchronously in init() to prevent UI flicker
    }
    
    func fetchUserProfile() async {
        do {
            // Always use unified current-user fetch
            let profile = try await profileService.fetchCurrentUserProfileAsync()
            await MainActor.run {
                self.user = profile
                self.cacheService.save(object: profile, for: self.profileCacheKey)
            }
        } catch {
            await MainActor.run { self._error = error }
        }
    }
    
    func fetchPlatformConnections() async {
        do {
            platformConnections = try await supabaseService.fetchPlatformConnections()
        } catch {
            self._error = error
        }
    }

    func disconnectPlatform(apiIdentifier: String) async {
        guard let userId = user?.id, let userUUID = UUID(uuidString: userId) else {
            _error = NSError(domain: "ProfileViewModel", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not logged in or invalid ID"])
            return
        }
        
        do {
            try await PlatformConnectionService.shared.deactivateConnection(userId: userUUID, platform: apiIdentifier)
            
            // Also update the local authorization state
            let authViewModel = MusicPlatformAuthViewModel.shared
            if apiIdentifier == "spotify" {
                authViewModel.disconnectSpotify()
            } else if apiIdentifier == "apple_music" {
                authViewModel.disconnectAppleMusic()
            }
            
            // Refresh the connections list from the server
            await fetchPlatformConnections()
        } catch {
            self._error = error
        }
    }
    
    func showMusicActivity() {
        showingActivitySheet = true
    }
    
    func updateProfile(name: String, bio: String, image: UIImage?) async {
        isLoading = true
        defer { isLoading = false }
        do {
            var avatarUrl: String? = nil
            if let image = image {
                // Upload new image and prepare to clear old cache if needed
                let newUrl = try await profileService.uploadProfileImage(image)
                avatarUrl = newUrl
                if let oldUrl = user?.avatar_url, oldUrl != newUrl {
                    try? await KingfisherManager.shared.cache.removeImage(forKey: oldUrl)
                    ImageReloadManager.shared.bump()
                }
            }
            guard let currentUser = try? await profileService.fetchCurrentUserProfileAsync() else {
                throw NSError(domain: "Profile", code: 404, userInfo: [NSLocalizedDescriptionKey: "User not found"])
            }
            // Backend only persists display_name (no first/last columns)
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)

            var updatedProfile = currentUser
            updatedProfile.display_name = trimmedName
            updatedProfile.avatar_url = avatarUrl ?? currentUser.avatar_url
            updatedProfile.bio = bio
            // Optimistic local update for instant UI feedback
            await MainActor.run { self.user = updatedProfile }
            let saved = try await profileService.updateProfile(updatedProfile)
            await MainActor.run { self.user = saved }
            NotificationCenter.default.post(name: .userProfileUpdated, object: nil)
        } catch {
            self._error = error
        }
    }
    
    func fetchData() async {
        // Prevent multiple simultaneous fetches
        guard loadDataTask == nil else { return }
        
        loadDataTask = Task {
            // Load cached counts immediately to prevent UI flicker
            let resolvedUUID = await resolveCurrentUserUUID()
            if FeatureFlags.enableProfileSummary, let uid = resolvedUUID {
                if let cached = ProfileSummaryService.shared.loadCachedSummary(for: uid.uuidString) {
                    await MainActor.run {
                        // Update both legacy and summary counts
                        self.summaryListensCount = cached.listens
                        self.summaryReviewsCount = cached.reviews
                        self.summaryRepliesCount = cached.replies
                        self.summaryPlaylistsCount = cached.playlists
                        // Legacy compatibility
                        self.totalListeningHistoryCount = cached.listens
                        self.cachedReviewCount = cached.reviews
                        self.replyCount = cached.replies
                    }
                }
                // Kick off live refresh; apply atomically
                Task {
                    if let summary = await ProfileSummaryService.shared.refreshSummary(for: uid) {
                        await MainActor.run {
                            // Update both legacy and summary counts
                            self.summaryListensCount = summary.listens
                            self.summaryReviewsCount = summary.reviews
                            self.summaryRepliesCount = summary.replies
                            self.summaryPlaylistsCount = summary.playlists
                            // Legacy compatibility
                            self.totalListeningHistoryCount = summary.listens
                            self.cachedReviewCount = summary.reviews
                            self.replyCount = summary.replies
                            let idStr = uid.uuidString
                            CacheService.shared.save(object: summary.listens, for: "user_listen_count_\(idStr)")
                            CacheService.shared.save(object: summary.reviews, for: "user_review_count_\(idStr)")
                            CacheService.shared.save(object: summary.replies, for: "user_reply_count_\(idStr)")
                        }
                    }
                }
            }
            if let uid = resolvedUUID?.uuidString {
                if let cachedListens: Int = cacheService.load(type: Int.self, for: "user_listen_count_\(uid)") {
                    print("[ProfileVM] Cache hit listens for current user=\(uid): \(cachedListens)")
                    await MainActor.run { self.totalListeningHistoryCount = cachedListens }
                }
                if let cachedReplies: Int = cacheService.load(type: Int.self, for: "user_reply_count_\(uid)") {
                    print("[ProfileVM] Cache hit replies for current user=\(uid): \(cachedReplies)")
                    await MainActor.run { self.replyCount = cachedReplies }
                }
                if let cachedReviews: Int = cacheService.load(type: Int.self, for: "user_review_count_\(uid)") {
                    print("[ProfileVM] Cache hit reviews for current user=\(uid): \(cachedReviews)")
                    await MainActor.run { self.cachedReviewCount = cachedReviews }
                }
            }
            
            // Check if we can use cached data
            if canUseCachedData() {
                return
            }
            
            isLoading = true
            let startTime = Date()
            
            do {
                // Load critical profile data first (for immediate display)
                await fetchUserProfileOptimized()
                hasLoadedProfile = true
                
                // Load additional data in parallel (in background)
                await loadAdditionalDataParallel()
                
                // Sync existing playlists to database for friends to see
                await syncPlaylistsToDatabase()
                
                let loadTime = Date().timeIntervalSince(startTime)
                performanceMetrics["profile_load"] = loadTime
            } catch {
                self._error = error
            }
            
            isLoading = false
            loadDataTask = nil
        }
        
        await loadDataTask?.value
    }
    
    /// Check if we can use cached data instead of fetching fresh data
    private func canUseCachedData() -> Bool {
        let now = Date()
        
        // Check if profile cache is still valid
        guard let profileFetch = lastDataFetch["profile"],
              let profileDuration = cacheDurations["profile"],
              let favoritesFetch = lastDataFetch["favorites"],
              let favoritesDuration = cacheDurations["favorites"] else {
            return false
        }

        let profileCacheValid = now.timeIntervalSince(profileFetch) < profileDuration && user != nil

        // Check if favorites cache is still valid
        let favoritesCacheValid = now.timeIntervalSince(favoritesFetch) < favoritesDuration && !favoriteSongs.isEmpty
        
        return profileCacheValid && favoritesCacheValid
    }
    
    func fetchListeningHistory() async {
        await fetchListeningHistoryOptimized()
    }
    
    func fetchUserFavorites() async {
        await fetchUserFavoritesOptimized()
    }
    
    /// Force refresh user favorites (useful when a new review is added)
    func forceRefreshUserFavorites() async {
        hasLoadedUserFavorites = false
        userFavoritesCache.removeAll()
        await fetchUserFavoritesOptimized()
    }
    
    /// Clear user favorites cache
    func clearUserFavoritesCache() {
        hasLoadedUserFavorites = false
        userFavoritesCache.removeAll()
    }
    
    /// Optimized user profile fetching with enhanced caching
    private func fetchUserProfileOptimized() async {
        // PHASE 2 OPTIMIZATION: Use shared data manager for faster loading
        // Try shared manager first (instant if available)
        if let sharedProfile = await SharedDataManager.shared.getCurrentUserProfile() {
            await MainActor.run {
                self.user = sharedProfile
            }
            return
        }
        
        // Fallback to local cache
        if let cachedProfile: Profile = cacheService.load(type: Profile.self, for: profileCacheKey) {
            await MainActor.run {
                self.user = cachedProfile
            }
        }

        do {
            let profile = try await profileService.fetchCurrentUserProfileAsync()
            await MainActor.run {
                self.user = profile
                self.cacheService.save(object: profile, for: self.profileCacheKey)
                self.lastDataFetch["profile"] = Date()
            }
            
            // Preload the avatar image if available
            if let avatarUrl = profile.avatarURL, !avatarUrl.isEmpty {

            }
        } catch {
            await MainActor.run {
                self._error = error
            }
        }
    }
    
    /// Load additional data in parallel for better performance
    private func loadAdditionalDataParallel() async {
        await PerformanceTracker.time("ProfileViewModel.loadAdditionalDataParallel") {
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    await PerformanceTracker.time("ProfileViewModel.fetchFavorites") {
                        await self.fetchFavoritesOptimized()
                    }
                }
                
                group.addTask {
                    await PerformanceTracker.time("ProfileViewModel.fetchFollowerInfo") {
                        await self.fetchFollowerInfoOptimized()
                    }
                }
                
                group.addTask {
                    await PerformanceTracker.time("ProfileViewModel.fetchListeningHistory") {
                        await self.fetchListeningHistoryOptimized()
                    }
                }
                
                group.addTask {
                    await PerformanceTracker.time("ProfileViewModel.fetchUserFavorites") {
                        await self.fetchUserFavoritesOptimized()
                    }
                }
                
                group.addTask {
                    await PerformanceTracker.time("ProfileViewModel.fetchPlaylists") {
                        await self.fetchPlaylistsOptimized()
                    }
                }
                
                group.addTask {
                    await PerformanceTracker.time("ProfileViewModel.fetchReplyCount") {
                        await self.fetchReplyCountOptimized()
                    }
                }
            }
        }
    }
    
    /// Optimized favorites fetching with parallel loading
    private func fetchFavoritesOptimized() async {
        // Try cache first
        if let cachedFavorites: [Song] = cacheService.load(type: [Song].self, for: favoritesCacheKey) {
            self.favoriteSongs = cachedFavorites
        }
        
        // Only fetch if we haven't loaded favorites yet
        guard !hasLoadedFavorites else {
            return
        }
        
        do {
            // Load favorites in parallel
            await withTaskGroup(of: (String, Any).self) { group in
                group.addTask {
                    do {
                        let songs = try await self.musicService.getFavoriteSongs()
                        return ("songs", songs)
                    } catch {
                        return ("songs", [])
                    }
                }
                
                group.addTask {
                    do {
                        let albums = try await self.musicService.getFavoriteAlbums()
                        return ("albums", albums)
                    } catch {
                        return ("albums", [])
                    }
                }
                
                group.addTask {
                    do {
                        guard let session = await AuthService.shared.session else {
                            return ("artists", [])
                        }
                        let userId = session.user.id
                        let artists = try await self.musicService.getFavoriteArtists(for: userId)
                        return ("artists", artists)
                    } catch {
                        return ("artists", [])
                    }
                }
                
                var results: [String: Any] = [:]
                for await (key, value) in group {
                    results[key] = value
                }
                
                let songs = results["songs"] as? [Song] ?? []
                let albums = results["albums"] as? [Album] ?? []
                let artists = results["artists"] as? [Artist] ?? []
                
                await MainActor.run {
                    if self.favoriteSongs != songs {
                        self.favoriteSongs = songs
                        self.cacheService.save(object: songs, for: self.favoritesCacheKey)
                    }
                    
                    self.favoriteAlbums = albums
                    self.favoriteArtists = artists.map { $0.name }
                    self.hasLoadedFavorites = true
                }
            }
        } catch {
            await MainActor.run {
                self._error = error
            }
        }
    }
    
    
    
    /// Optimized user favorites fetching
    private func fetchUserFavoritesOptimized() async {
        guard let session = AuthService.shared.session else {
            await MainActor.run {
                self._error = NSError(domain: "ProfileViewModel", code: 401, userInfo: [NSLocalizedDescriptionKey: "No active session"])
            }
            return
        }
        
        // Skip if we already have user favorites loaded
        guard !hasLoadedUserFavorites else {
            return
        }
        
        let userId = session.user.id
        
        do {
            // Fetch user reviews with optimized limit
            let userReviews = try await UnifiedReviewService.shared.fetchUserReviewsExcludingDiscoveries(
                userId: userId.uuidString,
                limit: 100
            )
            
            await MainActor.run {
                // Sort by creation date (newest first)
                let sortedReviews = userReviews.sorted { $0.createdAt > $1.createdAt }
                self.userFavorites = sortedReviews
                self.userFavoritesCache = sortedReviews
                self.hasLoadedUserFavorites = true
                // Save review count to cache
                if let uid = self.user?.id ?? AuthService.shared.session?.user.id.uuidString {
                    let reviewCount = sortedReviews.count
                    self.cachedReviewCount = reviewCount
                    CacheService.shared.save(object: reviewCount, for: "user_review_count_\(uid)")
                    print("[ProfileVM] Saved reviewCount=\(reviewCount) to cache for user=\(uid)")
                }
            }
        } catch {
            await MainActor.run {
                self._error = error
            }
        }
    }
    /// Optimized playlists fetching
    private func fetchPlaylistsOptimized() async {

        guard let session = AuthService.shared.session else { 
            return 
        }
        
        // Check platform connections first
        let spotifyConnected = SpotifyAuthService.shared.isAuthorized
        let appleMusicConnected = await AppleMusicAuthService.shared.isAuthorized()
        
        if !spotifyConnected && !appleMusicConnected {
            await MainActor.run {
                self.playlistError = "No music platforms connected. Please connect Spotify or Apple Music first."
            }
            return
        }
        
        do {
            let playlists = try await MusicServiceManager.shared.getUserPlaylists()
            
            await MainActor.run {
                self.playlists = playlists
                self.playlistError = nil
            }
            
            // Sync selected playlists to database so other users can see them
            await syncPlaylistsToDatabase()
        } catch {
            await MainActor.run {
                self.playlistError = error.localizedDescription
            }
        }
    }
    
    
    
    // MARK: - Setup Methods

    deinit {
        observerTokens.forEach { NotificationCenter.default.removeObserver($0) }
    }

    private func setupNotificationObservers() {
        observerTokens.append(
            NotificationCenter.default.addObserver(
                forName: NSNotification.Name("CommentAdded"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task {
                    await self?.forceRefreshReplyCount()
                }
            }
        )
        observerTokens.append(
            NotificationCenter.default.addObserver(
                forName: NSNotification.Name("CommentDeleted"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task {
                    await self?.forceRefreshReplyCount()
                }
            }
        )
        observerTokens.append(
            NotificationCenter.default.addObserver(
                forName: NSNotification.Name("CommentUpdated"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task {
                    await self?.forceRefreshReplyCount()
                }
            }
        )
        observerTokens.append(
            NotificationCenter.default.addObserver(
                forName: NSNotification.Name("followerCountsChanged"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task {
                    await self?.forceRefreshFollowerInfo()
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
                    await self?.forceRefreshListeningHistory()
                }
            }
        )
        observerTokens.append(
            NotificationCenter.default.addObserver(
                forName: NSNotification.Name("reviewCreated"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task {
                    await self?.forceRefreshUserFavorites()
                }
            }
        )
        observerTokens.append(
            NotificationCenter.default.addObserver(
                forName: .reviewDeleted,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let self = self else { return }
                let deletedId: String? = {
                    if let idStr = notification.object as? String { return idStr }
                    if let idUuid = notification.object as? UUID { return idUuid.uuidString }
                    return nil
                }()
                guard let deletedId = deletedId else { return }

                Task { @MainActor in
                    let deletedReview = self.userFavorites.first { $0.id.uuidString == deletedId }

                    let removedCount = self.userFavorites.count
                    self.userFavorites.removeAll { $0.id.uuidString == deletedId }
                    let newCount = self.userFavorites.count

                    if newCount < removedCount {
                        self.cachedReviewCount = max(0, self.cachedReviewCount - 1)
                        if let uid = self.user?.id ?? AuthService.shared.session?.user.id.uuidString {
                            CacheService.shared.save(object: self.cachedReviewCount, for: "user_review_count_\(uid)")
                        }
                    }

                    if let review = deletedReview {
                        switch review.itemType {
                        case "song":
                            if let song = review.toSong() {
                                self.favoriteSongs.removeAll { $0.id == song.id }
                            }
                        case "album":
                            if let album = review.toAlbum() {
                                self.favoriteAlbums.removeAll { $0.id == album.id }
                            }
                        case "artist":
                            if let artist = review.artist {
                                self.favoriteArtists.removeAll { $0 == artist }
                            }
                        default:
                            break
                        }
                    }

                    await self.forceRefreshUserFavorites()
                }
            }
        )
    }

    
    
    func fetchReview(byId reviewId: String) async -> UserFavorite? {
        guard let reviewIdUUID = UUID(uuidString: reviewId) else { return nil }
        return try? await UnifiedReviewService.shared.fetchReviewById(reviewIdUUID)
    }
    

    
    func addFavoriteSong(_ song: Song) async {
        do {
            // Simple check: only add if not already in favorites
            if !favoriteSongs.contains(where: { $0.id == song.id }) {
                try await musicService.addFavoriteSong(song)
                // Invalidate cache to ensure fresh data on next load
                cacheService.remove(for: favoritesCacheKey)
                hasLoadedFavorites = false
                await fetchFavoritesOptimized()
            }
        } catch {
            self._error = error
        }
    }
    
    func addFavoriteAlbum(_ album: Album) async {
        // Optimistic update: Add to UI immediately
        if !favoriteAlbums.contains(where: { $0.id == album.id }) {
            favoriteAlbums.insert(album, at: 0) // Insert at start so newest favorite appears first
        }
        
        // Background database operation
        do {
            try await musicService.addFavoriteAlbum(album)
            // Invalidate cache to ensure fresh data on next load
            cacheService.remove(for: favoritesCacheKey)
            // Success - no need to revert
        } catch {
            // Revert optimistic update on failure
            favoriteAlbums.removeAll { $0.id == album.id }
            self._error = error
        }
    }
    
    func addFavoriteArtist(_ artistName: String) async {
        // Optimistic update: Add to UI immediately
        if !favoriteArtists.contains(artistName) {
            favoriteArtists.insert(artistName, at: 0) // Insert at start so newest favorite appears first
        }
        // Background database operation
        do {
            try await musicService.addFavoriteArtist(artistName)
            
            // Invalidate cache to ensure fresh data on next load
            cacheService.remove(for: favoritesCacheKey)
            // Success - no need to revert
        } catch {
            // Revert optimistic update on failure
            favoriteArtists.removeAll { $0 == artistName }
            self._error = error
        }
    }
    
    func removeFavoriteSong(_ song: Song) async {
        // Optimistic update: Remove from UI immediately
        let originalSongs = favoriteSongs
        favoriteSongs.removeAll { $0.id == song.id }
        
        // Background database operation
        do {
            try await musicService.removeFavoriteSong(song)
            // Invalidate cache to ensure fresh data on next load
            cacheService.remove(for: favoritesCacheKey)
            // Success - no need to revert
        } catch {
            // Revert optimistic update on failure
            favoriteSongs = originalSongs
            self._error = error
        }
    }
    
    func removeFavoriteAlbum(_ album: Album) async {
        // Optimistic update: Remove from UI immediately
        let originalAlbums = favoriteAlbums
        favoriteAlbums.removeAll { $0.id == album.id }
        
        // Background database operation
        do {
            try await musicService.removeFavoriteAlbum(album)
            // Invalidate cache to ensure fresh data on next load
            cacheService.remove(for: favoritesCacheKey)
            // Success - no need to revert
        } catch {
            // Revert optimistic update on failure
            favoriteAlbums = originalAlbums
            self._error = error
        }
    }
    
    func removeFavoriteArtist(_ artistName: String) async {
        // Optimistic update: Remove from UI immediately
        let originalArtists = favoriteArtists
        favoriteArtists.removeAll { $0 == artistName }
        
        // Background database operation
        do {
            try await musicService.removeFavoriteArtist(artistName)
            // Invalidate cache
            cacheService.remove(for: favoritesCacheKey)
            // Success
        } catch {
            // Revert on failure
            await MainActor.run {
                self.favoriteArtists = originalArtists
                self._error = error
            }
        }
    }
    
    // Save profile with image, bio, website links, and name
    func saveProfile(name: String, profileImage: UIImage?, bio: String, websiteLinks: [String], authViewModel: AuthViewModel) async {
        isLoading = true
        defer { isLoading = false }
        do {
            print("[ProfileViewModel] saveProfile called name=\(name) bioLen=\(bio.count) links=\(websiteLinks.count) hasImage=\(profileImage != nil)")
            // Content filtering for bio
            if !bio.isEmpty {
                let bioFilterResult = ContentFilterService.shared.filterContent(bio)
                if !bioFilterResult.isAppropriate {
                    throw NSError(domain: "Profile", code: 400, userInfo: [NSLocalizedDescriptionKey: bioFilterResult.errorMessage ?? "Bio contains inappropriate content"])
                }
            }
            
            var avatarUrl: String? = nil
            if let image = profileImage {
                let newUrl = try await profileService.uploadProfileImage(image)
                avatarUrl = newUrl
            }

            // Get current profile to preserve existing data
            guard let currentUser = try? await profileService.fetchCurrentUserProfileAsync() else {
                throw NSError(domain: "Profile", code: 404, userInfo: [NSLocalizedDescriptionKey: "User not found"])
            }

            // Clear old avatar from cache if changed
            if let oldUrl = currentUser.avatar_url, let newUrl = avatarUrl, oldUrl != newUrl {
                // Remove the old image from Kingfisher cache and bump global version so views refresh
                try? await KingfisherManager.shared.cache.removeImage(forKey: oldUrl)
                ImageReloadManager.shared.bump()
                print("[AvatarCache] Cleared old avatar from cache and bumped reload version")
            }

            // Create updated profile. Backend only persists display_name (no first/last columns)
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)

            var updatedProfile = currentUser
            updatedProfile.display_name = trimmedName
            updatedProfile.avatar_url = avatarUrl ?? currentUser.avatar_url
            updatedProfile.bio = bio
            updatedProfile.website_links = websiteLinks.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            
            print("[ProfileViewModel] saveProfile updating display_name=\(trimmedName)")
            // Optimistic local update
            await MainActor.run { self.user = updatedProfile }
            let saved = try await profileService.updateProfile(updatedProfile)
            await MainActor.run { self.user = saved }
            NotificationCenter.default.post(name: .userProfileUpdated, object: nil)
            await authViewModel.refreshUser()
        } catch {
            print("[ProfileViewModel] saveProfile error=\(error.localizedDescription)")
            self._error = error
        }
    }
    
    
    func updateProfile(_ profile: Profile) {
        Task {
            do {
                try await profileService.updateProfile(profile)
                await fetchUserProfile()
            } catch {
                self._error = error
            }
        }
    }

    // MARK: - Username Change
    func changeUsername(to newUsername: String) async throws {
        guard var current = try? await profileService.fetchCurrentUserProfileAsync() else {
            throw NSError(domain: "ProfileViewModel", code: 404, userInfo: [NSLocalizedDescriptionKey: "User not found"])
        }
        // No-op if unchanged
        if current.username == newUsername { return }

        // Update only username, preserve other fields
        print("[ProfileViewModel] changeUsername from=\(current.username ?? "nil") to=\(newUsername)")
        current.username = newUsername
        // Optimistic local update
        let previous = user
        await MainActor.run { self.user = current }
        do {
            let saved = try await profileService.updateProfile(current)
            await MainActor.run { self.user = saved }
            NotificationCenter.default.post(name: .userProfileUpdated, object: nil)
        } catch {
            // Revert on failure
            await MainActor.run { self.user = previous }
            throw error
        }
    }
    
    // MARK: - Review Operations (Removed - Use UnifiedReviewService directly)
    // All review operations are now handled directly by UnifiedReviewService.shared
    // This eliminates unnecessary delegation and improves error handling
    
    // Force refresh methods for when you actually want to reload
    func forceRefreshProfile() async {
        cacheService.remove(for: profileCacheKey)
        hasLoadedProfile = false
        await fetchData()
    }
    
    func forceRefreshFavorites() async {
        cacheService.remove(for: favoritesCacheKey)
        hasLoadedFavorites = false
        await fetchFavoritesOptimized()
    }
    
    func forceRefreshFollowerInfo() async {
        cacheService.remove(for: followerInfoCacheKey)
        cacheService.remove(for: replyCountCacheKey)
        hasLoadedFollowerInfo = false
        await fetchFollowerInfo()
        await fetchReplyCount()
    }
    
    
    func forceRefreshAll() async {
        // Reset freshness so next appearance fetches new data
        lastTopArtistsFetch = nil
        cacheService.remove(for: profileCacheKey)
        cacheService.remove(for: favoritesCacheKey)
        cacheService.remove(for: followerInfoCacheKey)
        cacheService.remove(for: replyCountCacheKey)
        hasLoadedProfile = false
        hasLoadedFavorites = false
        hasLoadedFollowerInfo = false
        await fetchData()
    }
    
    // Function to clear all cache if something goes wrong
    func clearAllCache() {
        cacheService.clearAll()
        hasLoadedProfile = false
        hasLoadedFavorites = false
        hasLoadedFollowerInfo = false
        // Reset reply count to force refresh
        replyCount = 0
    }
    
    // MARK: - Privacy & Notification Settings
    
    func updatePrivacySettings(_ privacySettings: PrivacySettings) async {
        do {
            // Check if the user is changing from private to public
            let wasPrivate = user?.privacy_settings?.is_private_account ?? false
            let isNowPublic = !(privacySettings.is_private_account ?? false)
            // Track show_listening_activity transition (false -> true)
            let previousShowListening = user?.privacy_settings?.show_listening_activity ?? true
            let newShowListening = privacySettings.show_listening_activity ?? true
            
            try await profileService.updatePrivacySettings(privacySettings)
            
            // Update the local user object
            if var updatedUser = user {
                updatedUser.privacy_settings = privacySettings
                await MainActor.run {
                    self.user = updatedUser
                }
                
                // Clear profile cache to ensure fresh data on next fetch
                cacheService.remove(for: profileCacheKey)
                cacheService.remove(for: "current_user_profile")
            }

            // If listening activity was OFF and is now ON, set both an enable timestamp and a precise resume marker
            if previousShowListening == false && newShowListening == true {
                if let currentUserId = AuthService.shared.session?.user.id.uuidString ?? user?.id,
                   let uuid = UUID(uuidString: currentUserId) {
                    // 1) Coarse-grained: enable timestamp (now)
                    let enableKey = "listening_activity_enabled_at_\(currentUserId)"
                    UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: enableKey)

                    // 2) Precise resume marker: most recent existing history timestamp (or now if none)
                    var marker = Date()
                    if let latestHistory = try? await self.supabaseService.fetchListeningHistory(userId: uuid, limit: 1).first {
                        marker = latestHistory.timestamp
                    }
                    let resumeKey = "listening_activity_resume_marker_\(currentUserId)"
                    UserDefaults.standard.set(marker.timeIntervalSince1970, forKey: resumeKey)
                }
            }
            
            // If user changed from private to public, convert all pending follow requests to follows
            if wasPrivate && isNowPublic {
                do {
                    try await RelationshipService.shared.convertPendingRequestsToFollows()
                    
                    // Post notification to refresh notifications
                    NotificationCenter.default.post(name: .followRequestsChanged, object: nil)
                } catch {
                    // Don't fail the entire privacy update if this fails
                }
            }
        } catch {
            await MainActor.run {
                self._error = error
            }
        }
    }
    
    func updateNotificationSettings(_ notificationSettings: NotificationSettings) async {
        do {
            try await profileService.updateNotificationSettings(notificationSettings)
            // Update the local user object
            if var updatedUser = user {
                updatedUser.notification_settings = notificationSettings
                await MainActor.run {
                    self.user = updatedUser
                }
                
                // Clear profile cache to ensure fresh data on next fetch
                cacheService.remove(for: profileCacheKey)
                cacheService.remove(for: "current_user_profile")
            }
        } catch {
            await MainActor.run {
                self._error = error
            }
        }
    }
    
    // MARK: - Playlist Operations
    
    func fetchPlaylists() async {
        isLoadingPlaylists = true
        playlistError = nil
        
        do {
            let musicServiceManager = MusicServiceManager.shared
            let fetchedPlaylists = try await musicServiceManager.getUserPlaylists()
            
            await MainActor.run {
                self.playlists = fetchedPlaylists
                self.isLoadingPlaylists = false
            }
        } catch {
            await MainActor.run {
                self.playlistError = error.localizedDescription
                self.isLoadingPlaylists = false
            }
        }
    }
    
    func refreshPlaylists() async {
        await fetchPlaylists()
    }
    
    /// Sync existing UserDefaults playlists to database for friends to see
    func syncPlaylistsToDatabase() async {
        guard let session = AuthService.shared.session else { return }
        
        do {
            try await UserPlaylistService.shared.syncUserPlaylistsFromUserDefaults(for: session.user.id.uuidString)
        } catch {
        }
    }
    
    // Public wrapper for fetching favorites
    func fetchFavorites() async {
        await fetchFavoritesOptimized()
    }
    
    
    // MARK: - Lightweight in-memory cache
    private var commentCache: [String: [ReviewComment]] = [:]
    
    // Cache for user favorites to prevent unnecessary refetching
    private var userFavoritesCache: [UserFavorite] = []
    private var hasLoadedUserFavorites = false
} 
