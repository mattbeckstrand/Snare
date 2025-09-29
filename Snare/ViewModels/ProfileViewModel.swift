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
class ProfileViewModel: ObservableObject, ListeningHistoryViewModelProtocol, RepliesViewModelProtocol {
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
    
    private let supabaseService: SupabaseService
    private let profileService: ProfileService
    private let musicService: MusicService
    private let cacheService: CacheService
    private var cancellables = Set<AnyCancellable>()
    private var songSearchTask: Task<Void, Never>?
    private var albumSearchTask: Task<Void, Never>?
    private var artistSearchTask: Task<Void, Never>?
    
    // Track if data has been loaded to avoid unnecessary re-fetching
    private var hasLoadedProfile = false
    private var hasLoadedFavorites = false
    private var hasLoadedFollowerInfo = false
    
    private let profileCacheKey = "profile_cache" // legacy; will be cleared on updates
    private let favoritesCacheKey = "favorites_cache"
    private let followerInfoCacheKey = "follower_info_cache"
    private let replyCountCacheKey = "reply_count_cache"
    private let topArtistsCacheKey = "top_artists_cache"
    // Freshness tracking for top artists
    private var lastTopArtistsFetch: Date? = nil
    private let topArtistsTTL: TimeInterval = 300 // 5 minutes

    // MARK: - Top Albums caching & freshness
    private let topAlbumsCacheKey = "top_albums_cache"
    private var lastTopAlbumsFetch: Date? = nil
    private let topAlbumsTTL: TimeInterval = 300 // 5 minutes
    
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
            platformConnections = try await supabaseService.getPlatformConnections()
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
        let profileCacheValid = lastDataFetch["profile"] != nil &&
            now.timeIntervalSince(lastDataFetch["profile"]!) < cacheDurations["profile"]! &&
            user != nil
        
        // Check if favorites cache is still valid
        let favoritesCacheValid = lastDataFetch["favorites"] != nil &&
            now.timeIntervalSince(lastDataFetch["favorites"]!) < cacheDurations["favorites"]! &&
            !favoriteSongs.isEmpty
        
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
    
    /// Optimized follower info fetching
    private func fetchFollowerInfoOptimized() async {
        // Try cache first
        if let cachedFollowerInfo: FollowerInfo = cacheService.load(type: FollowerInfo.self, for: followerInfoCacheKey) {
            self.followers = cachedFollowerInfo.followers
            self.following = cachedFollowerInfo.following
            self.followerCount = cachedFollowerInfo.followers.count
            self.followingCount = cachedFollowerInfo.following.count
        }
        
        guard let userId = user?.id else { return }
        
        do {
            // Fetch followers and following in parallel
            let (followers, following) = await withTaskGroup(of: (String, [Profile]).self) { group in
                group.addTask {
                    do {
                        let currentUserId = try await ProfileService.shared.getCurrentUserId()
                        let followers = try await ProfileService.shared.getFollowers(userId: Foundation.UUID(uuidString: userId) ?? Foundation.UUID(), currentUserId: currentUserId)
                        return ("followers", followers)
                    } catch {
                        return ("followers", [])
                    }
                }
                
                group.addTask {
                    do {
                        let currentUserId = try await ProfileService.shared.getCurrentUserId()
                        let following = try await ProfileService.shared.getFollowing(userId: Foundation.UUID(uuidString: userId) ?? Foundation.UUID(), currentUserId: currentUserId)
                        return ("following", following)
                    } catch {
                        return ("following", [])
                    }
                }
                
                var results: [String: [Profile]] = [:]
                for await (key, value) in group {
                    results[key] = value
                }
                
                let followers = results["followers"] ?? []
                let following = results["following"] ?? []
                
                return (followers, following)
            }
            
            await MainActor.run {
                self.followers = followers
                self.following = following
                self.followerCount = followers.count
                self.followingCount = following.count
                
                // Cache the result
                self.cacheService.save(object: FollowerInfo(followers: followers, following: following), for: self.followerInfoCacheKey)
            }
        } catch {
            await MainActor.run {
                self._error = error
            }
        }
    }
    
    /// Optimized listening history fetching with pagination
    private func fetchListeningHistoryOptimized() async {
        guard let userId = user?.id else {
            await MainActor.run {
                self.listeningHistory = []
                self.listeningHistoryDisplay = []
                self.totalListeningHistoryCount = 0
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
        
        // If listening history is disabled, clear the display but keep the data in case it's re-enabled
        if !enableHistory {
            await MainActor.run {
                self.listeningHistoryDisplay = []
                self.totalListeningHistoryCount = 0
            }
            return
        }
        
        // Begin loading state for top artists
        let needsTopArtistRefresh = (lastTopArtistsFetch == nil) ||
            (Date().timeIntervalSince(lastTopArtistsFetch!) >= topArtistsTTL) ||
            artistDisplayItems.isEmpty
        
        if needsTopArtistRefresh {
            await MainActor.run {
                self.isLoadingTopArtists = true
            }
        }
        
        // Begin loading state for top albums
        let needsTopAlbumRefresh = (lastTopAlbumsFetch == nil) ||
            (Date().timeIntervalSince(lastTopAlbumsFetch!) >= topAlbumsTTL) ||
            albumDisplayItems.isEmpty
        
        if needsTopAlbumRefresh {
            await MainActor.run {
                self.isLoadingTopAlbums = true
            }
        }
        
        do {
            // Fetch count and history in parallel
            let (count, history) = await withTaskGroup(of: (String, Any).self) { group in
                group.addTask {
                    do {
                        let count = try await self.supabaseService.getListeningHistoryCount(userId: Foundation.UUID(uuidString: userId) ?? Foundation.UUID())
                        return ("count", count)
                    } catch {
                        return ("count", 0)
                    }
                }
                
                group.addTask {
                    do {
                        let history = try await self.supabaseService.fetchListeningHistory(userId: Foundation.UUID(uuidString: userId) ?? Foundation.UUID(), limit: 500)
                        return ("history", history)
                    } catch {
                        return ("history", [])
                    }
                }
                
                var results: [String: Any] = [:]
                for await (key, value) in group {
                    results[key] = value
                }
                
                let count = results["count"] as? Int ?? 0
                let history = results["history"] as? [ListeningHistory] ?? []
                
                return (count, history)
            }
            
            await MainActor.run {
                self.totalListeningHistoryCount = count
                self.listeningHistory = history
                self.listeningHistoryDisplay = self.createDisplayItemsWithPlayCounts(history)
                self.updateDisplayItems()
            }
            // Persist count to cache for instant hydration on next load
            if let uid = self.user?.id ?? AuthService.shared.session?.user.id.uuidString {
                CacheService.shared.save(object: count, for: "user_listen_count_\(uid)")
                print("[ProfileVM] Saved listenCount=\(count) to cache for user=\(uid)")
            }
            
            // Load top artists and albums in parallel if needed
            await withTaskGroup(of: Void.self) { group in
                if needsTopArtistRefresh {
                    group.addTask {
                        await self.loadTopArtistsFromDBOptimized()
                    }
                }
                
                if needsTopAlbumRefresh {
                    group.addTask {
                        await self.loadTopAlbumsFromDBOptimized()
                    }
                }
            }
        } catch {
            await MainActor.run {
                self._error = error
                self.isLoadingTopArtists = false
                self.isLoadingTopAlbums = false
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
    
    /// Optimized reply count fetching
    private func fetchReplyCountOptimized() async {
        guard let session = AuthService.shared.session else { return }
        
        let userId = session.user.id
        
        do {
            // Get all 4 types of content shown in RepliesView (same as full fetchReplyCount)
            async let commentCount = ReviewCommentService.shared.getAllUserCommentCount(userId: userId)
            async let repostCount = RepostService.shared.getUserRepostCount(userId: userId)
            async let reviewCount = SupabaseService.shared.getUserFavoriteCount(userId: userId)
            async let discoveryCount = SupabaseService.shared.getUserDiscoveryCount(userId: userId)
            
            let (comments, reposts, reviews, discoveries) = try await (commentCount, repostCount, reviewCount, discoveryCount)
            let totalCount = comments + reposts + reviews + discoveries
            
            await MainActor.run {
                self.replyCount = totalCount
                // Persist reply and review counts for hydration
                if let uid = self.user?.id ?? AuthService.shared.session?.user.id.uuidString {
                    CacheService.shared.save(object: totalCount, for: "user_reply_count_\(uid)")
                    CacheService.shared.save(object: reviews, for: "user_review_count_\(uid)")
                    self.cachedReviewCount = max(self.cachedReviewCount, reviews)
                    print("[ProfileVM] Saved replyCount=\(totalCount), reviewCount=\(reviews) to cache for user=\(uid)")
                }
            }
        } catch {
            await MainActor.run {
                self.replyCount = 0
            }
        }
    }
    
    /// Optimized top artists loading
    private func loadTopArtistsFromDBOptimized() async {
        guard let userId = user?.id else { return }

        // Check cache freshness
        if let lastFetch = lastTopArtistsFetch, Date().timeIntervalSince(lastFetch) < topArtistsTTL {
            await MainActor.run {
                self.artistDisplayItems = self.cacheService.load(type: [ArtistDisplayItem].self, for: self.topArtistsCacheKey) ?? []
                self.isLoadingTopArtists = false
            }
            return
        }

        do {
            // Use ListeningStatsService for better performance
            let topArtists = try await ListeningStatsService.shared.getTopArtists(userId: userId, limit: 50)
            
            await MainActor.run {
                self.artistDisplayItems = topArtists.map { artistWithPlays in
                    ArtistDisplayItem(
                        id: UUID(),
                        artistName: artistWithPlays.artistDisplay,
                        playCount: artistWithPlays.playCount,
                        lastPlayed: Date(), // Placeholder, as this data is not available
                        topSong: "", // Placeholder, as this data is not available
                        sources: [] // Placeholder, as this data is not available
                    )
                }
                
                // Cache the results
                self.cacheService.save(object: self.artistDisplayItems, for: self.topArtistsCacheKey)
                self.lastTopArtistsFetch = Date()
                self.isLoadingTopArtists = false
            }
        } catch {
            await MainActor.run {
                self.isLoadingTopArtists = false
            }
        }
    }

    /// Optimized top albums loading
    private func loadTopAlbumsFromDBOptimized() async {
        guard let userId = user?.id else { return }

        // Check cache freshness
        if let lastFetch = lastTopAlbumsFetch, Date().timeIntervalSince(lastFetch) < topAlbumsTTL {
            await MainActor.run {
                self.albumDisplayItems = self.cacheService.load(type: [AlbumDisplayItem].self, for: self.topAlbumsCacheKey) ?? []
                self.isLoadingTopAlbums = false
            }
            return
        }

        do {
            // Use ListeningStatsService for better performance
            let topAlbums = try await ListeningStatsService.shared.getTopAlbums(userId: userId, limit: 50)
            
            await MainActor.run {
                self.albumDisplayItems = topAlbums.map { albumWithPlays in
                    AlbumDisplayItem(
                        id: UUID(),
                        albumName: albumWithPlays.albumDisplay,
                        artistName: albumWithPlays.artistDisplay,
                        playCount: albumWithPlays.playCount,
                        lastPlayed: Date(), // Placeholder, as this data is not available
                        albumArtUrl: albumWithPlays.artworkUrl,
                        sources: Set(["aggregated"])
                    )
                }
                
                // Cache the results
                self.cacheService.save(object: self.albumDisplayItems, for: self.topAlbumsCacheKey)
                self.lastTopAlbumsFetch = Date()
                self.isLoadingTopAlbums = false
            }
        } catch {
            await MainActor.run {
                self.isLoadingTopAlbums = false
            }
        }
    }
    
    // MARK: - Setup Methods
    
    private func setupSearchDebouncing() {
        $songSearchText
            .debounce(for: .milliseconds(350), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] text in
                self?.performSongSearch(query: text)
            }.store(in: &cancellables)
        $albumSearchText
            .debounce(for: .milliseconds(350), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] text in
                self?.performAlbumSearch(query: text)
            }.store(in: &cancellables)
        $artistSearchText
            .debounce(for: .milliseconds(350), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] text in
                self?.performArtistSearch(query: text)
            }.store(in: &cancellables)
    }
    
    private func setupNotificationObservers() {
        // Listen for comment added/deleted notifications to refresh reply count
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("CommentAdded"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task {
                await self?.forceRefreshReplyCount()
            }
        }
        
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("CommentDeleted"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task {
                await self?.forceRefreshReplyCount()
            }
        }
        
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("CommentUpdated"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task {
                await self?.forceRefreshReplyCount()
            }
        }
        
        // Listen for follower count changes to refresh follower info
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("followerCountsChanged"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task {
                await self?.forceRefreshFollowerInfo()
            }
        }
        
        NotificationCenter.default.addObserver(
            forName: .listeningHistoryDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task {
                await self?.forceRefreshListeningHistory()
            }
        }
        
        // Listen for review creation to refresh user favorites
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("reviewCreated"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task {
                await self?.forceRefreshUserFavorites()
            }
        }
        
        // Listen for review deletion to immediately remove from UI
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
                // Find the deleted review to determine its type
                let deletedReview = self.userFavorites.first { $0.id.uuidString == deletedId }
                
                // Immediately remove from userFavorites array
                let removedCount = self.userFavorites.count
                self.userFavorites.removeAll { $0.id.uuidString == deletedId }
                let newCount = self.userFavorites.count
                
                // Update cached review count if a review was actually removed
                if newCount < removedCount {
                    self.cachedReviewCount = max(0, self.cachedReviewCount - 1)
                    // Persist the updated count
                    if let uid = self.user?.id ?? AuthService.shared.session?.user.id.uuidString {
                        CacheService.shared.save(object: self.cachedReviewCount, for: "user_review_count_\(uid)")
                    }
                }
                
                // Also remove from type-specific arrays if applicable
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
                
                // Also refresh to ensure complete sync
                await self.forceRefreshUserFavorites()
            }
        }
    }

    // MARK: - Load Top Albums Using Database RPC with caching
    private func loadTopAlbumsFromDB() async {
        guard let userId = user?.id else { return }

        // Check cache freshness
        if let lastFetch = lastTopAlbumsFetch, Date().timeIntervalSince(lastFetch) < topAlbumsTTL {
            await MainActor.run {
                self.albumDisplayItems = cacheService.load(type: [AlbumDisplayItem].self, for: topAlbumsCacheKey) ?? []
                self.isLoadingTopAlbums = false
            }
            return
        }

        // Load from cache first
        if let cachedAlbums: [AlbumDisplayItem] = cacheService.load(type: [AlbumDisplayItem].self, for: topAlbumsCacheKey) {
            await MainActor.run {
                self.albumDisplayItems = cachedAlbums
                self.isLoadingTopAlbums = false
            }
        }

        do {
            let rows = try await ListeningStatsService.shared.getTopAlbums(userId: userId, limit: 50)

            let items: [AlbumDisplayItem] = rows.map { row in
                AlbumDisplayItem(
                    id: UUID(),
                    albumName: row.albumDisplay,
                    artistName: row.artistDisplay,
                    playCount: row.playCount,
                    lastPlayed: Date(),
                    albumArtUrl: row.artworkUrl,
                    sources: Set(["aggregated"])
                )
            }

            // Compare with existing data to avoid unnecessary UI updates
            if self.albumDisplayItems != items {
                await MainActor.run {
                    self.albumDisplayItems = items
                    self.isLoadingTopAlbums = false
                    // Save to cache
                    self.cacheService.save(object: items, for: self.topAlbumsCacheKey)
                }
            }
            // Update fetch timestamp regardless
            self.lastTopAlbumsFetch = Date()
        } catch {
            await MainActor.run {
                self._error = error
                self.isLoadingTopAlbums = false
            }
        }
    }
    
    private func createDisplayItemsWithPlayCounts(_ history: [ListeningHistory]) -> [ListeningHistoryDisplayItem] {
        // Group listening history by song ID and count plays
        var songData: [UUID: (song: Song, playCount: Int, lastPlayed: Date, source: String)] = [:]
        
        // Process each listening history entry
        for entry in history {
            guard let song = entry.song else { continue }
            let songId = song.id
            
            if let existing = songData[songId] {
                // Update play count and last played date if this entry is more recent
                let newPlayCount = existing.playCount + 1
                let newLastPlayed = entry.timestamp > existing.lastPlayed ? entry.timestamp : existing.lastPlayed
                songData[songId] = (song: song, playCount: newPlayCount, lastPlayed: newLastPlayed, source: entry.source)
            } else {
                // First time seeing this song
                songData[songId] = (song: song, playCount: 1, lastPlayed: entry.timestamp, source: entry.source)
            }
        }
        
        // Convert to display items and sort by play count (most played first), then by last played
        return songData.values
            .map { data in
                ListeningHistoryDisplayItem(
                    id: data.song.id,
                    song: data.song,
                    playCount: data.playCount,
                    lastPlayed: data.lastPlayed,
                    source: data.source
                )
            }
            .sorted { first, second in
                // Sort by play count first (descending), then by last played (descending)
                if first.playCount != second.playCount {
                    return first.playCount > second.playCount
                }
                return first.lastPlayed > second.lastPlayed
            }
    }
    
    func updateDisplayItems() {
        let filteredHistory = filterHistoryByTimePeriod(listeningHistory, period: selectedTimePeriod)
        
        songDisplayItems = createSongDisplayItems(from: filteredHistory)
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
        var songData: [UUID: (song: Song, playCount: Int, lastPlayed: Date, sources: Set<String>)] = [:]
        
        // Process each listening history entry
        for entry in history {
            guard let song = entry.song else { continue }
            let songId = song.id
            
            if let existing = songData[songId] {
                // Update play count, last played date if more recent, and add source
                let newPlayCount = existing.playCount + 1
                let newLastPlayed = entry.timestamp > existing.lastPlayed ? entry.timestamp : existing.lastPlayed
                var sources = existing.sources
                sources.insert(entry.source)
                songData[songId] = (song: song, playCount: newPlayCount, lastPlayed: newLastPlayed, sources: sources)
            } else {
                // First time seeing this song
                songData[songId] = (song: song, playCount: 1, lastPlayed: entry.timestamp, sources: Set([entry.source]))
            }
        }
        
        // Convert to display items and sort by play count (most played first), then by last played
        return songData.values
            .map { data in
                SongDisplayItem(
                    id: data.song.id,
                    song: data.song,
                    playCount: data.playCount,
                    lastPlayed: data.lastPlayed,
                    sources: data.sources
                )
            }
            .sorted { first, second in
                if first.playCount != second.playCount {
                    return first.playCount > second.playCount
                }
                return first.lastPlayed > second.lastPlayed
            }
    }
    
    private func createAlbumDisplayItems(from history: [ListeningHistory]) -> [AlbumDisplayItem] {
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
        // Group plays by the full artist string (no splitting on features/collaborations)
        var artistData: [String: (id: UUID, artistName: String, playCount: Int, lastPlayed: Date, songCounts: [String: Int], sources: Set<String>)] = [:]

        for entry in history {
            guard let song = entry.song else { continue }
            let artistKey = song.artist.lowercased()
            let artistName = song.artist

            if let existing = artistData[artistKey] {
                let newPlayCount = existing.playCount + 1
                let newLastPlayed = entry.timestamp > existing.lastPlayed ? entry.timestamp : existing.lastPlayed
                var songCounts = existing.songCounts
                songCounts[song.title] = (songCounts[song.title] ?? 0) + 1
                var sources = existing.sources
                sources.insert(entry.source)
                artistData[artistKey] = (id: existing.id, artistName: artistName, playCount: newPlayCount, lastPlayed: newLastPlayed, songCounts: songCounts, sources: sources)
            } else {
                // First occurrence of this artist
                artistData[artistKey] = (
                    id: UUID(),
                    artistName: artistName,
                    playCount: 1,
                    lastPlayed: entry.timestamp,
                    songCounts: [song.title: 1],
                    sources: Set([entry.source])
                )
            }
        }

        // Convert aggregated data into display items
        return artistData.values
            .map { data in
                let topSong = data.songCounts.max { $0.value < $1.value }?.key ?? "Unknown"
                return ArtistDisplayItem(
                    id: data.id,
                    artistName: data.artistName,
                    playCount: data.playCount,
                    lastPlayed: data.lastPlayed,
                    topSong: topSong,
                    sources: data.sources
                )
            }
            .sorted { first, second in
                if first.playCount != second.playCount {
                    return first.playCount > second.playCount
                }
                return first.lastPlayed > second.lastPlayed
            }
    }
    
    func fetchFollowerInfo() async {
        
        if let cachedFollowers: [Profile] = cacheService.load(type: [Profile].self, for: followerInfoCacheKey) {
            self.followers = cachedFollowers
        }

        // Only fetch if we haven't loaded follower info yet
        guard !hasLoadedFollowerInfo else {
            return
        }
        
        do {
            let relationshipService = RelationshipService.shared
            
            // Get current user ID
            guard let session = AuthService.shared.session else {
                throw NSError(domain: "ProfileViewModel", code: 401, userInfo: [NSLocalizedDescriptionKey: "No active session"])
            }
            let userId = session.user.id
            
            async let followersTask = profileService.getFollowers(userId: userId, currentUserId: userId)
            async let followingTask = profileService.getFollowing(userId: userId, currentUserId: userId)
            
            let (fetchedFollowers, fetchedFollowing) = try await (followersTask, followingTask)
            
            await MainActor.run {
                if self.followers != fetchedFollowers {
                    self.followers = fetchedFollowers
                    self.cacheService.save(object: fetchedFollowers, for: self.followerInfoCacheKey)
                }
                self.following = fetchedFollowing
                self.followerCount = fetchedFollowers.count
                self.followingCount = fetchedFollowing.count
                self.hasLoadedFollowerInfo = true
            }
        } catch {
            await MainActor.run {
                self._error = error
            }
        }
    }
    
    func fetchReplyCount() async {
        // Try to load from cache first
        if let cachedCount: Int = cacheService.load(type: Int.self, for: replyCountCacheKey) {
            self.replyCount = cachedCount
        }
        
        do {
            guard let session = AuthService.shared.session else {
                throw NSError(domain: "ProfileViewModel", code: 401, userInfo: [NSLocalizedDescriptionKey: "No active session"])
            }
            let userId = session.user.id
            
            // Get all 4 types of content shown in RepliesView
            async let commentCount = ReviewCommentService.shared.getAllUserCommentCount(userId: userId)
            async let repostCount = RepostService.shared.getUserRepostCount(userId: userId)
            async let reviewCount = SupabaseService.shared.getUserFavoriteCount(userId: userId)
            async let discoveryCount = SupabaseService.shared.getUserDiscoveryCount(userId: userId)
            
            let (comments, reposts, reviews, discoveries) = try await (commentCount, repostCount, reviewCount, discoveryCount)
            let totalCount = comments + reposts + reviews + discoveries
            
            await MainActor.run {
                self.replyCount = totalCount
                self.cacheService.save(object: totalCount, for: self.replyCountCacheKey)
            }
        } catch {
            // Handle error silently
        }
    }
    
    func forceRefreshReplyCount() async {
        cacheService.remove(for: replyCountCacheKey)
        await fetchReplyCount()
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
    
    func searchArtists(query: String) async throws -> [String] {
        // Always use SpotifyService for global search
        let results = try await SpotifyService.shared.searchArtists(query: query)
        return results.map { $0.name }
    }
    
    func searchSongs(query: String) async throws -> [Song] {
        // Always use SpotifyService for global search
        return try await SpotifyService.shared.searchSongs(query: query)
    }

    func searchAlbums(query: String) async throws -> [Album] {
        // Always use SpotifyService for global search
        return try await SpotifyService.shared.searchAlbums(query: query)
    }
    
    func performSongSearch(query: String) {
        songSearchTask?.cancel()
        guard !query.isEmpty else { debouncedSongResults = []; searchError = nil; return }
        isSearchingSongs = true
        searchError = nil
        songSearchTask = Task { [weak self] in
            do {
                let results = try await self?.searchSongs(query: query) ?? []
                if !Task.isCancelled {
                    await MainActor.run {
                        self?.debouncedSongResults = results
                        self?.isSearchingSongs = false
                        self?.searchError = nil
                    }
                }
            } catch {
                let errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run {
                    self?.debouncedSongResults = []
                    self?.isSearchingSongs = false
                    self?.searchError = errorMessage
                }
            }
        }
    }
    
    func performAlbumSearch(query: String) {
        albumSearchTask?.cancel()
        guard !query.isEmpty else { debouncedAlbumResults = []; searchError = nil; return }
        isSearchingAlbums = true
        searchError = nil
        albumSearchTask = Task { [weak self] in
            do {
                let results = try await self?.searchAlbums(query: query) ?? []
                if !Task.isCancelled {
                    await MainActor.run {
                        self?.debouncedAlbumResults = results
                        self?.isSearchingAlbums = false
                        self?.searchError = nil
                    }
                }
            } catch {
                let errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run {
                    self?.debouncedAlbumResults = []
                    self?.isSearchingAlbums = false
                    self?.searchError = errorMessage
                }
            }
        }
    }
    
    func performArtistSearch(query: String) {
        artistSearchTask?.cancel()
        guard !query.isEmpty else { debouncedArtistResults = []; searchError = nil; return }
        isSearchingArtists = true
        searchError = nil
        artistSearchTask = Task { [weak self] in
            do {
                let results = try await self?.searchArtists(query: query) ?? []
                if !Task.isCancelled {
                    await MainActor.run {
                        self?.debouncedArtistResults = results
                        self?.isSearchingArtists = false
                        self?.searchError = nil
                    }
                }
            } catch {
                let errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run {
                    self?.debouncedArtistResults = []
                    self?.isSearchingArtists = false
                    self?.searchError = errorMessage
                }
            }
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
    
    func forceRefreshListeningHistory() async {
        guard let userId = user?.id else { return }
        SupabaseService.shared.clearListeningHistoryCache(for: UUID(uuidString: userId)!)
        await fetchListeningHistoryOptimized()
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
    
    /// Force refresh top albums data
    func forceRefreshTopAlbums() async {
        // Clear cache and reset timestamp
        cacheService.remove(for: topAlbumsCacheKey)
        lastTopAlbumsFetch = nil
        
        // Reload top albums
        await loadTopAlbumsFromDBOptimized()
    }
    
    /// Force refresh top artists data
    func forceRefreshTopArtists() async {
        // Clear cache and reset timestamp
        cacheService.remove(for: topArtistsCacheKey)
        lastTopArtistsFetch = nil
        
        // Reload top artists
        await loadTopArtistsFromDBOptimized()
    }
    
    // MARK: - Lightweight in-memory cache
    private var commentCache: [String: [ReviewComment]] = [:]
    
    // Cache for user favorites to prevent unnecessary refetching
    private var userFavoritesCache: [UserFavorite] = []
    private var hasLoadedUserFavorites = false
} 

