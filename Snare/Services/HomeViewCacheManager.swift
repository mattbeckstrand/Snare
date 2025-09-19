import Foundation
import Combine
import SwiftUI

/// PHASE 2 OPTIMIZATION: Ultra-fast HomeView caching for instant tab switching
@MainActor
class HomeViewCacheManager: ObservableObject {
    public static let shared = HomeViewCacheManager()
    
    // Cached feed data
    @Published var cachedFollowingActivity: [FeedItem] = []
    @Published var cachedRecentlyPlayed: [Song] = []
    @Published var cachedFollowingUsers: [Profile] = []
    // Frozen/presented avatar carousel ordering (keeps order stable until manual refresh)
    @Published var presentedFollowingUsers: [Profile] = []
    private var isCarouselOrderFrozen: Bool = false
    
    // Profile-specific caching for fast friend switching
    private var profileListeningHistoryCache: [String: (data: [ListeningHistory], timestamp: Date)] = [:]
    private let profileCacheDuration: TimeInterval = 1800 // 30 minutes (extended from 5 minutes)
    
    // Loading states
    @Published var isFeedLoading = false
    @Published var isRecentlyPlayedLoading = false
    @Published var feedError: String? = nil
    // Re-entry guard to prevent duplicate feed loads
    private var isFeedFetchInProgress = false
    
    // Cache timestamps
    private var lastFeedFetch: Date?
    private var lastRecentlyPlayedFetch: Date?
    private var lastFollowingUsersFetch: Date?
    private var isFollowingUsersInFlight: Bool = false
    
    // Cache durations (very aggressive for speed)
    private let feedCacheDuration: TimeInterval = 300 // 5 minutes
    private let recentlyPlayedCacheDuration: TimeInterval = 600 // 10 minutes
    private let followingUsersCacheDuration: TimeInterval = 300 // 5 minutes (reduced for better responsiveness to new music indicators)
    
    // Services
    private let cacheService = CacheService.shared
    private let sharedDataManager = SharedDataManager.shared
    private let relationshipService = RelationshipService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private let authService = AuthService.shared
    private let profileService = ProfileService.shared
    private let supabaseService = SupabaseService.shared
    
    // Track current Following fetch task to allow cancellation during manual prune
    private var followingFetchTask: Task<Void, Never>? = nil
    
    // Persisted state keys
    private let lastKnownUserIdKey = "last_known_user_id"
    private var lastKnownUserId: String? {
        get { UserDefaults.standard.string(forKey: lastKnownUserIdKey) }
        set { UserDefaults.standard.set(newValue, forKey: lastKnownUserIdKey) }
    }
    
    private init() {
        // Load cached data immediately
        loadCachedData()
        
        // Set up periodic cache cleanup
        setupPeriodicCacheCleanup()
        
        // Set up reactive auth monitoring (non-blocking)
        setupAuthMonitoring()

        // Prefetch avatars when following users cache updates
        NotificationCenter.default.addObserver(forName: .followingUsersUpdated, object: nil, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            if PerformanceFeatures.enableAvatarPrefetch {
                AvatarPrefetcher.shared.prefetchFirst(users: self.cachedFollowingUsers, count: 8)
            }
            // Keep presented list in sync with cached list according to freeze state
            self.syncPresentedUsersFromCached()
        }
    }
    
    /// Set up reactive auth monitoring instead of blocking wait loop
    private func setupAuthMonitoring() {
        Task.detached(priority: .background) {
            // Monitor auth state changes without blocking initialization
            var hasInitialRefresh = false
            
            while !hasInitialRefresh {
                // Check if auth is ready (non-blocking check)
                let authReady = await MainActor.run {
                    self.authService.session?.user.id != nil
                }
                
                if authReady {
                    // Remember the current user as last-known for future pre-auth cache restores
                    let uid: String? = await MainActor.run { self.authService.session?.user.id.uuidString }
                    if let uid = uid { await MainActor.run { self.lastKnownUserId = uid } }
                    // Minimal first paint: build and present a lightweight avatar list immediately
                    await self.buildMinimalPresentedFollowingUsers()
                    // Begin prefetch of top avatars right away for instant visual readiness
                    if PerformanceFeatures.enableAvatarPrefetch {
                        await MainActor.run {
                            AvatarPrefetcher.shared.prefetchFirst(users: self.presentedFollowingUsers, count: 8)
                        }
                    }
                    // Start the heavy pipeline in background to refine ordering and apply filters
                    Task.detached(priority: .userInitiated) {
                        _ = await self.loadAndSortFollowingUsers(forceRefresh: true)
                        // Debounce any reorder apply shortly after startup to coalesce signals
                        try? await Task.sleep(nanoseconds: 800_000_000)
                        await MainActor.run {
                            // Keep snapshot unless user has manually refreshed; syncing already handled in observers
                            self.syncPresentedUsersFromCached()
                        }
                    }
                    hasInitialRefresh = true
                } else {
                    // Brief sleep before next check (much shorter than before)
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                }
            }
        }
    }

    /// Build a minimal presented avatar list for first paint using only the current user and following profiles.
    /// This avoids heavy joins, activity lookups, and gating so the UI can render immediately on cold start.
    private func buildMinimalPresentedFollowingUsers(limit: Int = 0) async {
        // We are already on the main actor for this class; read session directly
        guard let currentUserUUID = self.authService.session?.user.id else { return }
        // Fetch current user and following in parallel, selecting Profiles only
        do {
            async let meTask: Profile = profileService.fetchCurrentUserProfileAsync()
            async let followingTask: [Profile] = relationshipService.fetchFollowing(for: currentUserUUID, currentUserId: currentUserUUID)
            var me = try await meTask
            var following = try await followingTask
            // Ensure current user is present and first
            var minimal: [Profile] = []
            // De-dup on lowercase id
            let followingSet = Set(following.map { $0.id.lowercased() })
            if !followingSet.contains(me.id.lowercased()) {
                minimal.append(me)
            }
            minimal.append(contentsOf: following)
            // Optional: apply a soft limit for ultra-fast first paint if requested
            if limit > 0 && minimal.count > limit {
                minimal = Array(minimal.prefix(limit))
            }
            // Update caches and presented list immediately, but don't override an already-restored snapshot
            await MainActor.run {
                self.cachedFollowingUsers = minimal
                self.lastFollowingUsersFetch = Date()
                // Persist following cache regardless
                self.cacheService.save(object: minimal, for: "homeview_following_users_cache_\(currentUserUUID.uuidString)")
                // Only set presented list if it's currently empty
                if self.presentedFollowingUsers.isEmpty {
                    self.presentedFollowingUsers = minimal
                    self.cacheService.save(object: minimal, for: "homeview_presented_following_users_snapshot_\(currentUserUUID.uuidString)")
                    NotificationCenter.default.post(name: .followingUsersUpdated, object: nil)
                }
            }
        } catch {
            // If minimal path fails, do nothing and let the heavy pipeline proceed
        }
    }

    // MARK: - Carousel Visibility Cache
    // Cache whether a user has ever tracked listening history
    private var hasEverTrackedCache: [String: (value: Bool, timestamp: Date)] = [:]
    private let hasEverTrackedCacheDuration: TimeInterval = 3600 // 1 hour
    
    /// Set up periodic cache cleanup to prevent memory issues
    private func setupPeriodicCacheCleanup() {
        Task {
            while true {
                try? await Task.sleep(nanoseconds: 300_000_000_000) // 5 minutes
                cleanupOldCacheEntries()
            }
        }
    }
    
    // MARK: - Feed Data Management
    
    func getFollowingActivity(forceRefresh: Bool = false) async -> [FeedItem] {
        // If force refresh is requested, load fresh data in background but return cached immediately
        if forceRefresh {
            print("[Following] getFollowingActivity(forceRefresh:true) returning cached immediately and starting background load at \(Date())")
            // Start loading fresh data with higher priority for better responsiveness
            followingFetchTask?.cancel()
            followingFetchTask = Task.detached(priority: .userInitiated) {
                await self.loadFollowingActivity()
            }
            // Return cached data immediately (even if stale) for instant UI
            return cachedFollowingActivity
        }
        
        // Return cached if available and fresh
        if !cachedFollowingActivity.isEmpty,
           let lastFetch = lastFeedFetch,
           Date().timeIntervalSince(lastFetch) < feedCacheDuration {
            return cachedFollowingActivity
        }
        
        // Load fresh data in background with higher priority
        followingFetchTask?.cancel()
        followingFetchTask = Task.detached(priority: .userInitiated) {
            await self.loadFollowingActivity()
        }
        
        // Return cached data immediately (even if stale) for instant UI
        return cachedFollowingActivity
    }
    
            private func loadFollowingActivity() async {
        // Global re-entry guard regardless of cache state
        guard !isFeedFetchInProgress else { 
            print("[Following] loadFollowingActivity: Already in progress, skipping")
            return 
        }
        if Task.isCancelled { return }
        print("[Following] loadFollowingActivity: Starting fetch at \(Date())")
        isFeedFetchInProgress = true
        defer { 
            isFeedFetchInProgress = false 
            print("[Following] loadFollowingActivity: Completed fetch at \(Date())")
        }
        let __perf_start = CFAbsoluteTimeGetCurrent()
        defer {
#if DEBUG
            let __perf_ms = (CFAbsoluteTimeGetCurrent() - __perf_start) * 1000
            print(String(format: "PERF HomeViewCache.loadFollowingActivity: %.1f ms", __perf_ms))
#endif
        }
        // Don't set loading state if we already have cached data (prevents feed from disappearing)
        let shouldSetLoading = cachedFollowingActivity.isEmpty
        if shouldSetLoading {
            guard !isFeedLoading else { return }
            isFeedLoading = true
        }
        
        do {
            let startTime = Date()
            if Task.isCancelled { return }
            
            // Use shared data manager for following users (much faster)
            var followingUsers = await sharedDataManager.getFollowingUsers()
            
            // Remove sample profile injection (tutorial disabled)
            // If brand-new user (no real followings) return empty feed immediately
            let realFollowings = followingUsers
            if realFollowings.isEmpty { 
                // REFRESH FIX: Only clear feed if we've never had any feed data before
                // This prevents clearing existing feed during temporary API failures
                let hasExistingFeedData = !cachedFollowingActivity.isEmpty
                
                if !hasExistingFeedData {
                    // Truly brand-new user - check if we need to add sample data
                    var feedData: [FeedItem] = []
                    
                    
                    await MainActor.run {
                        self.cachedFollowingActivity = feedData
                        let showExplicit = UserDefaults.standard.bool(forKey: "showExplicitContent")
                        self.cachedRecentlyPlayed = []
                        self.lastFeedFetch = Date()
                    }
                    // Remove any stale per-user cache that might linger
                    cacheService.remove(for: key("homeview_feed_cache"))
                } else {
                    // Keep existing feed data during temporary API issues
        
                }
                
                if shouldSetLoading { isFeedLoading = false }
                return
            }

            var userIdsToFetch = followingUsers.map { $0.id }
            // Add current user
            if let currentUser = AuthService.shared.session?.user {
                userIdsToFetch.append(currentUser.id.uuidString)
            }
            
            // Fetch data in parallel with aggressive timeouts
            let (allHistory, allReviews, discoveries, reposts) = await withTaskGroup(of: (String, Any?).self) { group in
                group.addTask {
                    do {
                        let history = try await withTimeout(seconds: 3) {
                            try await ListeningHistoryService.shared.getRecentActivityForUsers(
                                userIds: userIdsToFetch.compactMap(UUID.init)
                            )
                        }
                        return ("history", history)
                    } catch {
                        return ("history", [])
                    }
                }
                
                group.addTask {
                    do {
                        let reviews = try await withTimeout(seconds: 3) {
                            try await SupabaseService.shared.fetchRecentReviewsFromUsers(
                                userIdsToFetch.compactMap(UUID.init),
                                currentUserId: AuthService.shared.session?.user.id
                            )
                        }
                        return ("reviews", reviews)
                    } catch {
                        return ("reviews", [])
                    }
                }
                
                group.addTask {
                    do {
                        let discoveries = try await withTimeout(seconds: 3) {
                            try await DiscoveryService.shared.fetchDiscoveriesFromUsers(
                                userIdsToFetch.compactMap(UUID.init),
                                currentUserId: AuthService.shared.session?.user.id
                            )
                        }
                        return ("discoveries", discoveries)
                    } catch {
                        return ("discoveries", [])
                    }
                }
                
                group.addTask {
                    do {
                        let reposts = try await withTimeout(seconds: 3) {
                            try await self.fetchRecentReposts(userIds: userIdsToFetch)
                        }
                        return ("reposts", reposts)
                    } catch {
                        return ("reposts", [])
                    }
                }
                
                var results: [String: Any?] = [:]
                for await (key, value) in group {
                    if Task.isCancelled { return ([ListeningHistory](), [UserFavorite](), [Discovery](), [Repost]()) }
                    results[key] = value
                }
                
                let history = results["history"] as? [ListeningHistory] ?? []
                let reviews = results["reviews"] as? [UserFavorite] ?? []
                let discoveries = results["discoveries"] as? [Discovery] ?? []
                let reposts = results["reposts"] as? [Repost] ?? []
                
                return (history, reviews, discoveries, reposts)
            }
            
            // Process feed items
            var processedFeed = await processActivityFeed(
                history: allHistory,
                reviews: allReviews,
                discoveries: discoveries,
                reposts: reposts,
                userIdsToFetch: userIdsToFetch
            )
            if Task.isCancelled { return }

            // Preserve very recent locally-inserted top items to avoid flicker after posting
            // This protects against eventual consistency where new posts aren't in server results yet
            let recentThreshold = Date().addingTimeInterval(-60) // last 60 seconds
            let existingTop = self.cachedFollowingActivity.prefix(5)
            let recentLocalTop = existingTop.filter { self.getTimestamp(for: $0) >= recentThreshold }
            if !recentLocalTop.isEmpty {
                let processedIds = Set(processedFeed.map { $0.id })
                let uniqueRecent = recentLocalTop.filter { !processedIds.contains($0.id) }
                if !uniqueRecent.isEmpty {
                    processedFeed = uniqueRecent + processedFeed
                }
            }

            // Preserve previously-visible scenario posts if the new fetch omitted them (transient errors/RLS timing)
            // Keep within a reasonable window so stale scenarios don't vanish and reappear.
            do {
                let previousScenarioItems: [FeedItem] = self.cachedFollowingActivity.compactMap { item in
                    if case .scenario = item { return item } else { return nil }
                }
                if !previousScenarioItems.isEmpty {
                    let newScenarioIds = Set(processedFeed.compactMap { item -> String? in
                        if case .scenario(let sws) = item { return sws.scenario.id.uuidString.lowercased() }
                        return nil
                    })
                    let missingScenarios = previousScenarioItems.filter { item in
                        if case .scenario(let sws) = item {
                            return !newScenarioIds.contains(sws.scenario.id.uuidString.lowercased())
                        }
                        return false
                    }
                    if !missingScenarios.isEmpty {
                        print("[Following] Preserving \(missingScenarios.count) scenario items from previous cache to avoid flicker")
                        processedFeed.append(contentsOf: missingScenarios)
                        // Resort after merge
                        processedFeed.sort { a, b in self.getTimestamp(for: a) > self.getTimestamp(for: b) }
                    }
                }
            }
            
            // If processed feed is empty but we already have cached data, keep existing cache.
            // This avoids wiping the feed during temporary network issues/timeouts.
            if processedFeed.isEmpty && !self.cachedFollowingActivity.isEmpty {
                // Surface a soft error so the UI can show an inline message
                await MainActor.run { self.feedError = "Unstable connection. Showing cached content." }
                // Keep existing cache and exit gracefully
                if shouldSetLoading { isFeedLoading = false }
                return
            }
            
            // Update cache
            await MainActor.run {
                let oldIds = Set(self.cachedFollowingActivity.map { "\($0.id)" })
                let newIds = Set(processedFeed.map { "\($0.id)" })
                let removedIds = oldIds.subtracting(newIds)
                let addedIds = newIds.subtracting(oldIds)
                let oldCount = self.cachedFollowingActivity.count
                print("[Following] Cache: Setting cachedFollowingActivity from \(oldCount) to \(processedFeed.count) items")
                self.cachedFollowingActivity = processedFeed
                print("[Following] Cache: @Published cachedFollowingActivity updated, should trigger SwiftUI refresh")
                self.lastFeedFetch = Date()
                self.feedError = nil
                if !removedIds.isEmpty || !addedIds.isEmpty {
                    print("[Following] Cache updated at \(Date()) added=\(addedIds.count) removed=\(removedIds.count)")
                    print("[Following] Cache: oldCount=\(oldCount) newCount=\(processedFeed.count)")
                    if !removedIds.isEmpty {
                        print("[Following] Cache: REMOVED IDs: \(Array(removedIds).prefix(3))")
                    }
                } else {
                    print("[Following] Cache updated at \(Date()) with no add/remove changes")
                }
                print("[Following] Cache: About to post followingActivityUpdated notification")
                NotificationCenter.default.post(name: .followingActivityUpdated, object: nil)
                print("[Following] Cache: followingActivityUpdated notification posted")
            }
            
            // Cache the processed feed
            cacheService.save(object: processedFeed, for: key("homeview_feed_cache"))
            
        } catch {
            // Surface a soft error so the UI can show an inline message
            await MainActor.run { self.feedError = "Unstable connection. Showing cached content." }
        }
        
        // Only reset loading state if we set it
        if shouldSetLoading {
            isFeedLoading = false
        }
    }

    /// Cancel any in-flight Following fetch to avoid racing/cancelling prune queries during manual refresh
    func pauseFollowingFetchForPrune() async {
        if followingFetchTask != nil {
            print("[Following] pauseFollowingFetchForPrune: Cancelling in-flight following fetch before prune")
        }
        followingFetchTask?.cancel()
        followingFetchTask = nil
        // Small delay to allow underlying requests to tear down cleanly
        try? await Task.sleep(nanoseconds: 100_000_000)
    }
    
    // MARK: - Recently Played Management
    
    func getRecentlyPlayed(forceRefresh: Bool = false) async -> [Song] {
        // If force refresh is requested, load fresh data in background but return cached immediately
        if forceRefresh {
            // Start loading fresh data in background
            Task.detached(priority: .background) {
                await self.loadRecentlyPlayed()
            }
            // Return cached data immediately (even if stale) for instant UI
            return cachedRecentlyPlayed
        }
        
        // Return cached if available and fresh
        if !cachedRecentlyPlayed.isEmpty,
           let lastFetch = lastRecentlyPlayedFetch,
           Date().timeIntervalSince(lastFetch) < recentlyPlayedCacheDuration {
            return cachedRecentlyPlayed
        }
        
        // Load fresh data in background
        Task.detached(priority: .background) {
            await self.loadRecentlyPlayed()
        }
        
        // Return cached data immediately (even if stale) for instant UI
        return cachedRecentlyPlayed
    }
    
    private func loadRecentlyPlayed() async {
        guard !isRecentlyPlayedLoading else {
            return
        }
        
        // Don't load recently played if user is not authenticated
        guard AuthService.shared.session != nil else { 
            return 
        }
        
        isRecentlyPlayedLoading = true
        let start = Date()
        
        do {
            let songs = try await UnifiedSongService.shared.getRecentlyPlayed(limit: 30)
            
            await MainActor.run {
                self.cachedRecentlyPlayed = songs
                self.lastRecentlyPlayedFetch = Date()
            }
            
            // Cache the recently played
            cacheService.save(object: songs, for: key("homeview_recently_played_cache"))
            
        } catch {
            let elapsed = Date().timeIntervalSince(start)
        }
        
        isRecentlyPlayedLoading = false
        let elapsed = Date().timeIntervalSince(start)
    }
    
    // MARK: - Centralized Data Updates
    
    /// CENTRALIZED: Single method to update all recent plays data across the app
    func updateRecentPlaysData() async {
        // Prevent multiple simultaneous updates
        guard !isRecentlyPlayedLoading else { 
            return 
        }
        
        // Update the cache
        await loadRecentlyPlayed()
        
        // Post notification for other components to update
        await MainActor.run {
            NotificationCenter.default.post(name: .recentPlaysUpdated, object: nil)
        }
    }
    
    /// CENTRALIZED: Get recent plays with option to force update
    func getRecentPlaysWithUpdate(forceUpdate: Bool = false) async -> [Song] {
        if forceUpdate {
            await updateRecentPlaysData()
        }
        return await getRecentlyPlayed(forceRefresh: false)
    }
    
    // MARK: - Following Users Management
    
    func getFollowingUsers() async -> [Profile] {
        #if DEBUG
        let __perf_start_get = CFAbsoluteTimeGetCurrent()
        #endif
        // Return cached if available and fresh, but ensure current user is first
        if !cachedFollowingUsers.isEmpty,
           let lastFetch = lastFollowingUsersFetch,
           Date().timeIntervalSince(lastFetch) < followingUsersCacheDuration {
            // Always re-sort the cached list in-memory to reflect latest blue-ring/avatar/lastViewed changes
            let resorted = await resortUsers(cachedFollowingUsers)
            let correctedUsers = await ensureCurrentUserFirst(resorted)
            // Apply carousel visibility rules
            let filteredUsers = await filterProfilesForCarousel(correctedUsers)
            
            // Update cache if list changed
            if filteredUsers != cachedFollowingUsers {
                await MainActor.run {
                    self.cachedFollowingUsers = filteredUsers
                    #if DEBUG
                    print("PERF Cache: following users ready (\(filteredUsers.count))")
                    #endif
                    NotificationCenter.default.post(name: .followingUsersUpdated, object: nil)
                }
                cacheService.save(object: filteredUsers, for: key("homeview_following_users_cache"))
            }
            #if DEBUG
            let __perf_ms_get_cached = (CFAbsoluteTimeGetCurrent() - __perf_start_get) * 1000
            print(String(format: "PERF Cache.getFollowingUsers (cached path): %.1f ms (count=%d)", __perf_ms_get_cached, filteredUsers.count))
            #endif
            return filteredUsers
        }
        
        // Load and sort following users with current user first
        let sortedUsers = await loadAndSortFollowingUsers()
        
        await MainActor.run {
            self.cachedFollowingUsers = sortedUsers
            self.lastFollowingUsersFetch = Date()
        }
        
        // Cache the following users
        cacheService.save(object: sortedUsers, for: key("homeview_following_users_cache"))
        
        // Final verification: ensure current user is first
        let finalUsers = await ensureCurrentUserFirst(sortedUsers)
        
        // Update cache if order was corrected
        if finalUsers != sortedUsers {
            await MainActor.run {
                self.cachedFollowingUsers = finalUsers
                // Notify that following users have been updated
                #if DEBUG
                print("PERF Cache: following users ready (\(finalUsers.count))")
                #endif
                NotificationCenter.default.post(name: .followingUsersUpdated, object: nil)
            }
            cacheService.save(object: finalUsers, for: key("homeview_following_users_cache"))
        }
        #if DEBUG
        let __perf_ms_get_cold = (CFAbsoluteTimeGetCurrent() - __perf_start_get) * 1000
        print(String(format: "PERF Cache.getFollowingUsers (cold path): %.1f ms (count=%d)", __perf_ms_get_cold, finalUsers.count))
        #endif
        
        return finalUsers
    }
    
    func loadAndSortFollowingUsers(forceRefresh: Bool = false, bypassDebounce: Bool = false) async -> [Profile] {
        #if DEBUG
        let __perf_start = CFAbsoluteTimeGetCurrent()
        #endif
        #if DEBUG
        print("[AvatarOrder] loadAndSortFollowingUsers(start) forceRefresh=\(forceRefresh) cachedCount=\(cachedFollowingUsers.count) frozen=\(isCarouselOrderFrozen)")
        #endif
        if PerformanceFeatures.enableFollowingUsersDebounce {
            if isFollowingUsersInFlight && !bypassDebounce {
                #if DEBUG
                print("PERF Cache.loadAndSortFollowingUsers: debounce (already in-flight)")
                #endif
                return cachedFollowingUsers
            }
        }
        isFollowingUsersInFlight = true
        defer { isFollowingUsersInFlight = false }
        // If not force refresh, return cached if available and fresh
        if !forceRefresh,
           !cachedFollowingUsers.isEmpty,
           let lastFetch = lastFollowingUsersFetch,
           Date().timeIntervalSince(lastFetch) < followingUsersCacheDuration {
            #if DEBUG
            let __perf_ms_fast = (CFAbsoluteTimeGetCurrent() - __perf_start) * 1000
            print(String(format: "PERF Cache.loadAndSortFollowingUsers (fast return): %.1f ms (count=%d)", __perf_ms_fast, cachedFollowingUsers.count))
            #endif
            return cachedFollowingUsers
        }
        
        do {
            // Get following users
            #if DEBUG
            let __t_follow_start = CFAbsoluteTimeGetCurrent()
            #endif
            let followingUsers = try await relationshipService.fetchFollowing(for: authService.session?.user.id ?? UUID())
            #if DEBUG
            let __ms_follow = (CFAbsoluteTimeGetCurrent() - __t_follow_start) * 1000
            print(String(format: "PERF Cache.following_fetch: %.1f ms (count=%d)", __ms_follow, followingUsers.count))
            #endif
            
            // Get current user profile
            #if DEBUG
            let __t_profile_start = CFAbsoluteTimeGetCurrent()
            #endif
            guard let currentProfile = try? await profileService.fetchCurrentUserProfileAsync() else {
                #if DEBUG
                let __ms_profile_fail = (CFAbsoluteTimeGetCurrent() - __t_profile_start) * 1000
                print(String(format: "PERF Cache.current_profile_fetch (failed): %.1f ms", __ms_profile_fail))
                #endif
                return followingUsers
            }
            #if DEBUG
            let __ms_profile = (CFAbsoluteTimeGetCurrent() - __t_profile_start) * 1000
            print(String(format: "PERF Cache.current_profile_fetch: %.1f ms", __ms_profile))
            #endif
            
            // Combine all users (current user + following users)
            var allUsers = [currentProfile]
            allUsers.append(contentsOf: followingUsers)
            
            // Safety check: ensure current user is always in the list (case-insensitive comparison)
            if !allUsers.contains(where: { $0.id.lowercased() == currentProfile.id.lowercased() }) {
                allUsers.insert(currentProfile, at: 0)
            }
            
            
            // Get recent activity for sorting
            #if DEBUG
            let __t_activity_start = CFAbsoluteTimeGetCurrent()
            #endif
            let userIds = allUsers.compactMap { UUID(uuidString: $0.id) }
            let recentActivity = try await listeningHistoryService.getRecentActivityForUsers(userIds: userIds)
            #if DEBUG
            let __ms_activity = (CFAbsoluteTimeGetCurrent() - __t_activity_start) * 1000
            print(String(format: "PERF Cache.recent_activity_fetch: %.1f ms (users=%d, activities=%d)", __ms_activity, userIds.count, recentActivity.count))
            #endif
            
            // Group activity by user and count recent plays (last 7 days)
            let sevenDaysAgo = Date().addingTimeInterval(-7 * 24 * 60 * 60)
            var userActivityCounts: [String: Int] = [:]
            
            for activity in recentActivity {
                if activity.timestamp > sevenDaysAgo {
                    let userId = activity.userId.uuidString
                    userActivityCounts[userId, default: 0] += 1
                }
            }
            
            // CRITICAL: Ensure current user is always first, regardless of any other sorting
            guard let currentUserId = authService.session?.user.id.uuidString else {
                return allUsers
            }
            
            // Find current user and separate from others (case-insensitive comparison)
            let currentUser = allUsers.first { $0.id.lowercased() == currentUserId.lowercased() }
            let otherUsers = allUsers.filter { $0.id.lowercased() != currentUserId.lowercased() }
            
            
            // Ensure blue-ring indicators are fresh so sorting prioritizes correctly
            #if DEBUG
            print("PERF Cache: indicators updated (pre-sort)")
            #endif
            await NewMusicIndicatorService.shared.updateNewMusicIndicators()
            let ringCountPreSort = allUsers.filter { NewMusicIndicatorService.shared.hasNewMusic(for: $0.id) }.count
            #if DEBUG
            print("[AvatarOrder] indicators updated: ringCount(pre-sort)=\(ringCountPreSort) of total=\(allUsers.count)")
            #endif

            // Choose sorting strategy
            #if DEBUG
            let __t_sort_start = CFAbsoluteTimeGetCurrent()
            #endif
            var sortedOtherUsers: [Profile]
            if ringCountPreSort == 0 {
                // Activity-first fallback with daily rotation tie-breaker
                sortedOtherUsers = HomeViewCacheManager.sortProfilesActivityFirst(
                    otherUsers,
                    currentUserId: currentUserId,
                    recentActivity: recentActivity,
                    sevenDayCounts: userActivityCounts
                )
            } else {
                // Normal priority (rings/custom avatar/lastViewed/alphabetical)
                sortedOtherUsers = HomeViewCacheManager.sortProfilesByPriority(otherUsers, currentUserId: currentUserId)
            }
            #if DEBUG
            let __ms_sort = (CFAbsoluteTimeGetCurrent() - __t_sort_start) * 1000
            print(String(format: "PERF Cache.sort_profiles: %.1f ms (count=%d)", __ms_sort, otherUsers.count))
            #endif
            
            // Remove Snare sample profile injection (tutorial disabled)
            // CRITICAL: Always put current user first, then sorted other users
            var finalSortedUsers: [Profile] = []
            if let currentUser = currentUser {
                finalSortedUsers.append(currentUser)
            }
            finalSortedUsers.append(contentsOf: sortedOtherUsers)
            
            // FINAL VERIFICATION: Ensure current user is absolutely first
            let verifiedUsers = await ensureCurrentUserFirst(finalSortedUsers)
            
            // Apply carousel visibility rules
            #if DEBUG
            let __t_filter_start = CFAbsoluteTimeGetCurrent()
            #endif
            let filteredUsers = await filterProfilesForCarousel(verifiedUsers)
            #if DEBUG
            let __ms_filter = (CFAbsoluteTimeGetCurrent() - __t_filter_start) * 1000
            print(String(format: "PERF Cache.carousel_filter: %.1f ms (input=%d, output=%d)", __ms_filter, verifiedUsers.count, filteredUsers.count))
            #endif
            #if DEBUG
            let ringCountFiltered = filteredUsers.filter { NewMusicIndicatorService.shared.hasNewMusic(for: $0.id) }.count
            print("[AvatarOrder] post-filter: ringCount=\(ringCountFiltered) presentedCount=\(presentedFollowingUsers.count) cachedCount=\(cachedFollowingUsers.count)")
            #endif
            
            // Update cache with filtered users
            await MainActor.run {
                self.cachedFollowingUsers = filteredUsers
                self.lastFollowingUsersFetch = Date()
                
                // Notify that following users have been updated
                #if DEBUG
                print("PERF Cache: following users ready (\(filteredUsers.count))")
                #endif
                NotificationCenter.default.post(name: .followingUsersUpdated, object: nil)
                #if DEBUG
                self.debugLogCurrentOrders(reason: "loadAndSortFollowingUsers(final)")
                #endif
            }
            
            // Cache the following users
            cacheService.save(object: filteredUsers, for: key("homeview_following_users_cache"))
            
            
            // Detailed order debugging
            for (index, user) in filteredUsers.enumerated() {
                let hasNewMusic = NewMusicIndicatorService.shared.hasNewMusic(for: user.id)
                let lastViewed = NewMusicIndicatorService.shared.getLastViewedTime(for: user.id)
                let indicator = hasNewMusic ? "🔵" : "⚪"
                let lastViewedText = lastViewed == Date.distantPast ? "never" : "\(Int(Date().timeIntervalSince(lastViewed)/60))m ago"
            }
            
            let usersWithBlueCircles = filteredUsers.filter { NewMusicIndicatorService.shared.hasNewMusic(for: $0.id) }
            
            // Show users who haven't been viewed recently
            let neverViewedUsers = filteredUsers.filter { NewMusicIndicatorService.shared.getLastViewedTime(for: $0.id) == Date.distantPast }
            
            #if DEBUG
            let __perf_ms_total = (CFAbsoluteTimeGetCurrent() - __perf_start) * 1000
            print(String(format: "PERF Cache.loadAndSortFollowingUsers total: %.1f ms (final=%d)", __perf_ms_total, filteredUsers.count))
            #endif
            return filteredUsers
            
        } catch {
            #if DEBUG
            let __perf_ms_err = (CFAbsoluteTimeGetCurrent() - __perf_start) * 1000
            print(String(format: "PERF Cache.loadAndSortFollowingUsers error path: %.1f ms (fallback resort from cached)", __perf_ms_err))
            #endif
            // Fallback: Re-sort from cached data in-memory so manual refresh still updates order
            let resorted = await resortUsers(cachedFollowingUsers)
            let corrected = await ensureCurrentUserFirst(resorted)
            let filtered = await filterProfilesForCarousel(corrected)
            await MainActor.run {
                self.cachedFollowingUsers = filtered
                self.lastFollowingUsersFetch = Date()
                NotificationCenter.default.post(name: .followingUsersUpdated, object: nil)
                #if DEBUG
                self.debugLogCurrentOrders(reason: "loadAndSortFollowingUsers(fallback)")
                #endif
            }
            cacheService.save(object: filtered, for: key("homeview_following_users_cache"))
            return filtered
        }
    }
    
    // MARK: - Centralized Sorting Logic
    
    /// Centralized sorting function that all components should use
    /// This ensures consistent ordering across the entire app
    static func sortProfilesByPriority(_ profiles: [Profile], currentUserId: String? = nil) -> [Profile] {
        guard profiles.count > 1 else { return profiles }
        
        let currentUserId = currentUserId ?? AuthService.shared.session?.user.id.uuidString
        
        return profiles.sorted { user1, user2 in
            // First priority: current user always comes first
            if let currentUserId = currentUserId {
                let isCurrentUser1 = user1.id.lowercased() == currentUserId.lowercased()
                let isCurrentUser2 = user2.id.lowercased() == currentUserId.lowercased()
                
                if isCurrentUser1 != isCurrentUser2 {
                    return isCurrentUser1 && !isCurrentUser2
                }
            }
            
            // Second priority: Blue circles (new music) come first
            let hasNewMusic1 = NewMusicIndicatorService.shared.hasNewMusic(for: user1.id)
            let hasNewMusic2 = NewMusicIndicatorService.shared.hasNewMusic(for: user2.id)
            
            if hasNewMusic1 != hasNewMusic2 {
                return hasNewMusic1 && !hasNewMusic2
            }
            
            // Third priority: Within each group (blue circle or no blue circle), custom avatars first
            let hasCustomAvatar1 = HomeViewCacheManager.hasRealCustomAvatar(user1)
            let hasCustomAvatar2 = HomeViewCacheManager.hasRealCustomAvatar(user2)
            
            if hasCustomAvatar1 != hasCustomAvatar2 {
                return hasCustomAvatar1 && !hasCustomAvatar2
            }
            
            // Fourth priority: last viewed time (least recently viewed first)
            let lastViewed1 = NewMusicIndicatorService.shared.getLastViewedTime(for: user1.id)
            let lastViewed2 = NewMusicIndicatorService.shared.getLastViewedTime(for: user2.id)
            
            if lastViewed1 != lastViewed2 {
                return lastViewed1 < lastViewed2
            }
            
            // Final priority: alphabetical by display name or username
            let name1 = user1.display_name ?? user1.username ?? ""
            let name2 = user2.display_name ?? user2.username ?? ""
            
            return name1.localizedCaseInsensitiveCompare(name2) == .orderedAscending
        }
    }

    /// Activity-first fallback when no blue rings are present.
    /// Priorities:
    /// 1) Most recently played (desc)
    /// 2) 7-day play count (desc)
    /// 3) Least recently viewed (asc)
    /// 4) Daily rotation (deterministic per day)
    /// 5) Alphabetical
    static func sortProfilesActivityFirst(
        _ profiles: [Profile],
        currentUserId: String,
        recentActivity: [ListeningHistory],
        sevenDayCounts: [String: Int]
    ) -> [Profile] {
        guard profiles.count > 1 else { return profiles }

        // Build most recent play timestamp per user
        var mostRecentByUser: [String: Date] = [:]
        for h in recentActivity {
            let uid = h.userId.uuidString
            if let existing = mostRecentByUser[uid] {
                if h.timestamp > existing { mostRecentByUser[uid] = h.timestamp }
            } else {
                mostRecentByUser[uid] = h.timestamp
            }
        }

        func lastViewed(_ id: String) -> Date {
            return NewMusicIndicatorService.shared.getLastViewedTime(for: id)
        }

        func dailyRotationScore(for id: String, date: Date = Date()) -> Int {
            let cal = Calendar.current
            let year = cal.component(.year, from: date)
            let dayOfYear = cal.ordinality(of: .day, in: .year, for: date) ?? 0
            let seed = year * 1000 + dayOfYear
            var acc = 0
            for s in id.unicodeScalars { acc = (acc &+ Int(s.value)) % 10000 }
            return (acc ^ seed) % 10000
        }

        #if DEBUG
        let activeCount = profiles.filter { mostRecentByUser[$0.id] != nil }.count
        print("[AvatarOrder] mode=activity-first activeUsers=\(activeCount) of \(profiles.count)")
        #endif

        return profiles.sorted { a, b in
            let aRecent = mostRecentByUser[a.id] ?? Date.distantPast
            let bRecent = mostRecentByUser[b.id] ?? Date.distantPast
            if aRecent != bRecent { return aRecent > bRecent }

            let a7 = sevenDayCounts[a.id] ?? 0
            let b7 = sevenDayCounts[b.id] ?? 0
            if a7 != b7 { return a7 > b7 }

            let aViewed = lastViewed(a.id)
            let bViewed = lastViewed(b.id)
            if aViewed != bViewed { return aViewed < bViewed }

            let aRot = dailyRotationScore(for: a.id)
            let bRot = dailyRotationScore(for: b.id)
            if aRot != bRot { return aRot < bRot }

            let nameA = a.display_name ?? a.username ?? ""
            let nameB = b.display_name ?? b.username ?? ""
            return nameA.localizedCaseInsensitiveCompare(nameB) == .orderedAscending
        }
    }
    
    /// Improved avatar detection that distinguishes between real custom avatars and default/generic ones
    internal static func hasRealCustomAvatar(_ user: Profile) -> Bool {
        guard let avatarUrl = user.avatar_url, !avatarUrl.isEmpty else {
            return false
        }
        
        // Check for known default/generic avatar patterns
        let lowercasedUrl = avatarUrl.lowercased()
        
        // Common default avatar patterns - expanded list
        let defaultPatterns = [
            "default",
            "placeholder",
            "generic",
            "anonymous",
            "unknown",
            "avatar_default",
            "default_avatar",
            "placeholder_avatar",
            "user_default",
            "default_user",
            "anonymous_user",
            "unknown_user",
            "gravatar",
            "identicon",
            "monsterid",
            "wavatar",
            "retro",
            "robohash",
            "initials",
            "profile_default",
            "default_profile",
            "user_placeholder",
            "avatar_placeholder",
            "profile_placeholder",
            "empty_avatar",
            "no_avatar",
            "missing_avatar",
            "fallback_avatar",
            "system_avatar",
            "auto_avatar",
            "generated_avatar"
        ]
        
        // Check if URL contains any default patterns
        for pattern in defaultPatterns {
            if lowercasedUrl.contains(pattern) {
                return false
            }
        }
        
        // Check for common default avatar URLs and services
        let defaultUrls = [
            "https://example.com/default-avatar.png",
            "https://example.com/placeholder.png",
            "https://example.com/generic-avatar.jpg",
            "https://www.gravatar.com/avatar/",
            "https://api.dicebear.com/",
            "https://ui-avatars.com/",
            "https://robohash.org/",
            "https://avatars.dicebear.com/",
            "https://api.multiavatar.com/",
            "https://avatars.io/",
            "https://www.avatarapi.com/",
            "https://api.adorable.io/",
            "https://api.avataaars.com/"
        ]
        
        for defaultUrl in defaultUrls {
            if lowercasedUrl.contains(defaultUrl.lowercased()) {
                return false
            }
        }
        
        // Check for common default avatar file names
        let defaultFileNames = [
            "default.png",
            "default.jpg",
            "default.jpeg",
            "placeholder.png",
            "placeholder.jpg",
            "placeholder.jpeg",
            "avatar.png",
            "avatar.jpg",
            "avatar.jpeg",
            "user.png",
            "user.jpg",
            "user.jpeg",
            "profile.png",
            "profile.jpg",
            "profile.jpeg",
            "icon.png",
            "icon.jpg",
            "icon.jpeg"
        ]
        
        for fileName in defaultFileNames {
            if lowercasedUrl.contains(fileName.lowercased()) {
                return false
            }
        }
        
        // If it's a local asset like "logo_bw", it's a custom avatar
        if avatarUrl == "logo_bw" {
            return true
        }
        
        // Check for very short URLs that might be default avatars
        if avatarUrl.count < 10 {
            return false
        }
        
        // Check for URLs that end with common default extensions without meaningful paths
        if lowercasedUrl.hasSuffix("/avatar.png") || 
           lowercasedUrl.hasSuffix("/avatar.jpg") || 
           lowercasedUrl.hasSuffix("/avatar.jpeg") ||
           lowercasedUrl.hasSuffix("/default.png") ||
           lowercasedUrl.hasSuffix("/default.jpg") ||
           lowercasedUrl.hasSuffix("/default.jpeg") {
            return false
        }
        
        // STRICT MODE: Only consider it a custom avatar if it has a clear, meaningful URL
        // This is more conservative and will push more avatars to the "default" category
        
        // Check if URL looks like a real image service (not a default service)
        let realImageServices = [
            "supabase.co",
            "cloudinary.com",
            "imgur.com",
            "flickr.com",
            "instagram.com",
            "facebook.com",
            "googleusercontent.com",
            "amazonaws.com",
            "digitaloceanspaces.com",
            "cloudflare.com",
            "fastly.com",
            "cdn.jsdelivr.net",
            "unpkg.com"
        ]
        
        var hasRealImageService = false
        for service in realImageServices {
            if lowercasedUrl.contains(service.lowercased()) {
                hasRealImageService = true
                break
            }
        }
        
        // If it doesn't have a real image service, it's likely a default avatar
        if !hasRealImageService {
            return false
        }
        
        // Additional check: URL should be reasonably long (real images usually have longer URLs)
        if avatarUrl.count < 30 {
            return false
        }
        
        // For now, only consider it a custom avatar if it passes all these strict checks
        return true
    }
    
    // MARK: - Cache Management
    
    private func key(_ base: String) -> String {
        if let uid = authService.session?.user.id.uuidString {
            return "\(base)_\(uid)"
        }
        return base
    }
    
    private func loadCachedData() {
        // Determine a user id to use for per-user caches: prefer current session, else last-known
        let resolvedUserId: String? = authService.session?.user.id.uuidString ?? lastKnownUserId
        
        // Wipe legacy global caches once (for users upgrading without reinstall)
        // Preserve caches at startup when enabled to allow instant first paint
        if !PerformanceFeatures.preserveHomeViewCachesOnStartup {
            cacheService.remove(for: "homeview_feed_cache")
            if let uid = resolvedUserId {
                cacheService.remove(for: "homeview_following_users_cache_\(uid)")
                cacheService.remove(for: "homeview_recently_played_cache_\(uid)")
                cacheService.remove(for: "homeview_presented_following_users_snapshot_\(uid)")
            }
        }
        
        // Load cached feed (uses old per-user key helper if session exists)
        if let cachedFeed: [FeedItem] = cacheService.load(type: [FeedItem].self, for: key("homeview_feed_cache")) {
            cachedFollowingActivity = cachedFeed
        }
        
        // Load cached recently played (per-user when available)
        if let uid = resolvedUserId,
           let cachedSongs: [Song] = cacheService.load(type: [Song].self, for: "homeview_recently_played_cache_\(uid)") {
            cachedRecentlyPlayed = cachedSongs
        }
        
        // Load cached following users (per-user when available) and ensure current user is first
        if let uid = resolvedUserId,
           let cachedUsers: [Profile] = cacheService.load(type: [Profile].self, for: "homeview_following_users_cache_\(uid)") {
            cachedFollowingUsers = cachedUsers
            #if DEBUG
            print("PERF Startup: loaded cached following users count=\(cachedUsers.count)")
            #endif
            // Schedule a correction in the background
            Task {
                let correctedUsers = await self.ensureCurrentUserFirst(cachedUsers)
                if correctedUsers != cachedUsers {
                    await MainActor.run {
                        self.cachedFollowingUsers = correctedUsers
                    }
                    self.cacheService.save(object: correctedUsers, for: "homeview_following_users_cache_\(uid)")
                    NotificationCenter.default.post(name: .followingUsersUpdated, object: nil)
                }
            }
        }
        
        // Load the last-presented snapshot immediately for instant first paint (pre-auth allowed)
        if let uid = resolvedUserId,
           let presentedSnapshot: [Profile] = cacheService.load(type: [Profile].self, for: "homeview_presented_following_users_snapshot_\(uid)") {
            presentedFollowingUsers = presentedSnapshot
            isCarouselOrderFrozen = true
            #if DEBUG
            print("PERF Startup: restored presented avatar snapshot count=\(presentedSnapshot.count) (frozen)")
            #endif
            if PerformanceFeatures.enableAvatarPrefetch {
                AvatarPrefetcher.shared.prefetchFirst(users: presentedSnapshot, count: 8)
            }
        }
    }
    
    // Helper function to ensure current user is always first
    // Lightweight resort that uses centralized sorting logic
    private func resortUsers(_ users: [Profile]) async -> [Profile] {
        return HomeViewCacheManager.sortProfilesByPriority(users)
    }
    
    private func ensureCurrentUserFirst(_ users: [Profile]) async -> [Profile] {
        // Try to get current user ID with multiple fallbacks
        var currentUserId: String?
        
        // First try: direct auth service
        currentUserId = authService.session?.user.id.uuidString
        
        // Second try: try to get it from the profile service as a fallback
        if currentUserId == nil {
            if let currentProfile = try? await profileService.fetchCurrentUserProfileAsync() {
                currentUserId = currentProfile.id
            }
        }
        
        // Third try: look for a profile that matches the current user's characteristics
        if currentUserId == nil {
            // Look for a profile that might be the current user based on common patterns
            // This is a fallback for when auth service is completely unavailable
            for user in users {
                // Check if this user has characteristics that suggest they're the current user
                // (e.g., has a complete profile, recent activity, etc.)
                if user.display_name != nil && user.avatar_url != nil {
                    // This is a heuristic - assume the most complete profile might be the current user
                    currentUserId = user.id
                    break
                }
            }
        }
        
        // If we still can't find the current user, return the list as-is but log the issue
        guard let currentUserId = currentUserId else {
            return users
        }
        
        
        // Check if current user is already first (case-insensitive comparison)
        if let firstUser = users.first, firstUser.id.lowercased() == currentUserId.lowercased() {
            return users
        }
        
        // Find current user and move to front (case-insensitive comparison)
        if let currentUserIndex = users.firstIndex(where: { $0.id.lowercased() == currentUserId.lowercased() }) {
            var reorderedUsers = users
            let currentUser = reorderedUsers.remove(at: currentUserIndex)
            reorderedUsers.insert(currentUser, at: 0)
            
            return reorderedUsers
        }
        
        return users
    }
    
    func invalidateFeedCache() {
        cachedFollowingActivity = []
        lastFeedFetch = nil
        cacheService.remove(for: key("homeview_feed_cache"))
    }
    
    func invalidateRecentlyPlayedCache() {
        cachedRecentlyPlayed = []
        lastRecentlyPlayedFetch = nil
        cacheService.remove(for: key("homeview_recently_played_cache"))
    }
    
    func invalidateAllCaches() {
        invalidateFeedCache()
        invalidateRecentlyPlayedCache()
        invalidateFollowingUsersCache()
    }

    /// Mark feed cache as fresh after local insertions to avoid immediate background refresh overriding new items
    func bumpFeedCacheFreshness() {
        lastFeedFetch = Date()
    }
    
    /// Immediately remove an item from the cache by ID for responsive deletions
    func removeItemFromCache(id: String) {
        let before = cachedFollowingActivity.count
        cachedFollowingActivity.removeAll { item in
            switch item {
            case .review(let review, _):
                return review.id.uuidString == id
            case .discovery(let discovery, _):
                return discovery.id.uuidString == id
            case .scenario(let scenarioWithStats):
                return scenarioWithStats.scenario.id.uuidString == id
            case .repost(let repost):
                // For reposts, we need to check the content ID and user ID
                // This will be handled by the view model with more specific logic
                return false
            case .listening:
                return false
            }
        }
        let after = cachedFollowingActivity.count
        let removed = before - after
        if removed > 0 {
            print("[Following] Cache removal by id at \(Date()) removed=\(removed) id=\(id)")
        }
    }

    // MARK: - Following Prune & Validation
    private var isFollowingPruneInProgress = false
    
    /// Validate that the top few Following items still exist on the server and remove any that do not (reviews/discoveries only)
    func validateTopFollowingItemsExistence(maxCount: Int = 20) async {
        print("[Following] validateTop: Starting validation of top \(maxCount) items at \(Date())")
        // Prevent overlapping prunes/validations
        guard !isFollowingPruneInProgress else {
            print("[Following] validateTop: Prune already in progress, skipping")
            return
        }
        isFollowingPruneInProgress = true
        defer { isFollowingPruneInProgress = false }
        do {
            // Snapshot the exact items the UI is likely showing
            let snapshot: [FeedItem] = await MainActor.run { Array(self.cachedFollowingActivity.prefix(maxCount)) }
            print("[Following] validateTop: Checking \(snapshot.count) items from cachedFollowingActivity")
            guard !snapshot.isEmpty else { 
                print("[Following] validateTop: No items to validate, returning")
                return 
            }
            
            var reviewIds: [String] = []
            var discoveryIds: [String] = []
            let recentThreshold = Date().addingTimeInterval(-60)
            for item in snapshot {
                let ts = self.getTimestamp(for: item)
                // Do not skip top items; we want immediate deletion correctness.
                switch item {
                case .review(let fav, _):
                    reviewIds.append(fav.id.uuidString)
                case .discovery(let disc, _):
                    discoveryIds.append(disc.id.uuidString)
                default:
                    continue
                }
            }
            guard !reviewIds.isEmpty || !discoveryIds.isEmpty else {
                print("[Following] validateTop: No review/discovery IDs to validate after threshold filter")
                return
            }
            
            struct IdRow: Decodable { let id: String }
            var existingReviewIds = Set<String>()
            var existingDiscoveryIds = Set<String>()
            let client = supabaseService.client
            if !reviewIds.isEmpty {
                let rows: [IdRow] = try await client.database
                    .from("reviews")
                    .select("id")
                    .in("id", values: reviewIds)
                    .execute()
                    .value
                existingReviewIds = Set(rows.map { $0.id.lowercased() })
            }
            if !discoveryIds.isEmpty {
                let rows: [IdRow] = try await client.database
                    .from("discoveries")
                    .select("id")
                    .in("id", values: discoveryIds)
                    .execute()
                    .value
                existingDiscoveryIds = Set(rows.map { $0.id.lowercased() })
            }
            let removedReviewIds = Set(reviewIds.map { $0.lowercased() }).subtracting(existingReviewIds)
            let removedDiscoveryIds = Set(discoveryIds.map { $0.lowercased() }).subtracting(existingDiscoveryIds)
            print("[Following] validateTop: Found reviews=\(reviewIds.count), discoveries=\(discoveryIds.count); server has reviews=\(existingReviewIds.count), discoveries=\(existingDiscoveryIds.count)")
            if removedReviewIds.isEmpty && removedDiscoveryIds.isEmpty {
                print("[Following] validateTop: No items to remove in top \(maxCount)")
                return
            }
            await MainActor.run {
                self.cachedFollowingActivity.removeAll { item in
                    switch item {
                    case .review(let fav, _):
                        return removedReviewIds.contains(fav.id.uuidString.lowercased())
                    case .discovery(let disc, _):
                        return removedDiscoveryIds.contains(disc.id.uuidString.lowercased())
                    default:
                        return false
                    }
                }
                let totalRemoved = removedReviewIds.count + removedDiscoveryIds.count
                print("[Following] validateTop: Removed=\(totalRemoved) (reviews=\(removedReviewIds.count), discoveries=\(removedDiscoveryIds.count))")
            }
        } catch {
            print("[Following] validateTop: Error during validation: \(error)")
        }
    }
    
    /// Prune deleted items from a larger window of Following items (reviews/discoveries only)
    func pruneDeletedFollowingItems(maxCount: Int = 50, source: String = "unspecified") async {
        print("[Following] pruneDeletedFollowingItems: Starting prune with source=\(source) at \(Date())")
        // Prevent overlapping prunes
        guard !isFollowingPruneInProgress else {
            print("[Following] pruneDeletedFollowingItems: Already in progress, skipping")
            return
        }
        isFollowingPruneInProgress = true
        defer { isFollowingPruneInProgress = false }
        do {
            let snapshot: [FeedItem] = await MainActor.run { Array(self.cachedFollowingActivity.prefix(maxCount)) }
            print("[Following] pruneDeletedFollowingItems: Checking \(snapshot.count) items in cachedFollowingActivity")
            var reviewIds: [String] = []
            var discoveryIds: [String] = []
            let recentThreshold = Date().addingTimeInterval(-60)
            for item in snapshot {
                let ts = self.getTimestamp(for: item)
                switch item {
                case .review(let fav, _):
                    reviewIds.append(fav.id.uuidString)
                case .discovery(let disc, _):
                    discoveryIds.append(disc.id.uuidString)
                default:
                    continue
                }
            }
            struct IdRow: Decodable { let id: String }
            var existingReviewIds = Set<String>()
            var existingDiscoveryIds = Set<String>()
            let client = supabaseService.client
            if !reviewIds.isEmpty {
                let rows: [IdRow] = try await client.database
                    .from("reviews")
                    .select("id")
                    .in("id", values: reviewIds)
                    .execute()
                    .value
                existingReviewIds = Set(rows.map { $0.id.lowercased() })
            }
            if !discoveryIds.isEmpty {
                let rows: [IdRow] = try await client.database
                    .from("discoveries")
                    .select("id")
                    .in("id", values: discoveryIds)
                    .execute()
                    .value
                existingDiscoveryIds = Set(rows.map { $0.id.lowercased() })
            }
            let removedReviewIds = Set(reviewIds.map { $0.lowercased() }).subtracting(existingReviewIds)
            let removedDiscoveryIds = Set(discoveryIds.map { $0.lowercased() }).subtracting(existingDiscoveryIds)
            print("[Following] pruneDeletedFollowingItems: Found reviews=\(reviewIds.count), discoveries=\(discoveryIds.count) in top \(maxCount)")
            print("[Following] pruneDeletedFollowingItems: Server has reviews=\(existingReviewIds.count), discoveries=\(existingDiscoveryIds.count)")
            guard !removedReviewIds.isEmpty || !removedDiscoveryIds.isEmpty else {
                print("[Following] pruneDeletedFollowingItems: No items to remove, all still exist on server")
                return
            }
            await MainActor.run {
                self.cachedFollowingActivity.removeAll { item in
                    switch item {
                    case .review(let fav, _):
                        return removedReviewIds.contains(fav.id.uuidString.lowercased())
                    case .discovery(let disc, _):
                        return removedDiscoveryIds.contains(disc.id.uuidString.lowercased())
                    default:
                        return false
                    }
                }
                let totalRemoved = removedReviewIds.count + removedDiscoveryIds.count
                print("[Following] Prune (source=\(source)) at \(Date()) removed=\(totalRemoved) (reviews=\(removedReviewIds.count), discoveries=\(removedDiscoveryIds.count))")
            }
        } catch {
            print("[Following] pruneDeletedFollowingItems: Error during pruning: \(error)")
        }
    }
    
    /// Remove a repost from the cache by content ID and user ID for responsive unreposting
    func removeRepostFromCache(contentId: UUID, userId: UUID) {
        let before = cachedFollowingActivity.count
        cachedFollowingActivity.removeAll { item in
            if case .repost(let repost) = item {
                return repost.contentId == contentId && repost.userId == userId
            }
            return false
        }
        let after = cachedFollowingActivity.count
        let removed = before - after
        if removed > 0 {
            print("[Following] Cache removal of repost at \(Date()) removed=\(removed) contentId=\(contentId.uuidString) userId=\(userId.uuidString)")
        }
    }
    
    func invalidateFollowingUsersCache() {
        cachedFollowingUsers = []
        lastFollowingUsersFetch = nil
        cacheService.remove(for: key("homeview_following_users_cache"))
    }
    
    /// Force refresh the following users cache and ensure current user is first
    func forceRefreshFollowingUsers() async {
        // Invalidate all caches first
        invalidateFollowingUsersCache()
        
        // Force a complete refresh
        await loadAndSortFollowingUsers(forceRefresh: true)
        
        // Notify that following users have been updated
        NotificationCenter.default.post(name: .followingUsersUpdated, object: nil)
    }
    
    /// ENHANCED: Force refresh all data including sync
    func forceRefreshAllData() async {
        // Force a quick sync first to get latest data
        await MusicServiceManager.shared.quickSync()
        
        // Wait for sync to complete
        try? await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds
        
        // Clear all caches
        clearAllCaches()
        
        // Reload all data
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.loadFollowingActivity() }
            group.addTask { await self.loadRecentlyPlayed() }
            group.addTask { await self.loadAndSortFollowingUsers(forceRefresh: true) }
        }
        
        // Post notifications
        await MainActor.run {
            NotificationCenter.default.post(name: .recentPlaysUpdated, object: nil)
            NotificationCenter.default.post(name: .followingUsersUpdated, object: nil)
        }
    }

    /// Gentle, non-destructive refresh that preserves existing cached data and avoids skeleton flashes
    /// - Note: Does not clear caches or flip loading to true when data exists. Fetches fresh data in background
    ///   and posts notifications so views can update without a temporary empty state.
    func gentleRefreshAllData() async {
        // Refresh everything in parallel without clearing existing caches
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.loadFollowingActivity() }
            group.addTask { await self.loadRecentlyPlayed() }
            group.addTask { await self.loadAndSortFollowingUsers(forceRefresh: true) }
        }

        // Notify dependents to update UI once background loads finish
        await MainActor.run {
            NotificationCenter.default.post(name: .recentPlaysUpdated, object: nil)
            NotificationCenter.default.post(name: .followingUsersUpdated, object: nil)
            NotificationCenter.default.post(name: .followingActivityUpdated, object: nil)
        }
    }
    
    /// ENHANCED: Refresh recent plays with sync coordination - SIMPLIFIED to prevent crashes
    func refreshRecentPlaysWithSync() async {
        let startTime = Date()
        
        // Use the enhanced sync method with better coordination
        let success = await MusicServiceManager.shared.syncManagerInstance.quickSyncWithCoordination()
        
        if success {
            // Enhanced sync completed successfully
        } else {
            // Enhanced sync failed, falling back to basic sync
            await MusicServiceManager.shared.quickSync()
        }
        
        // Clear listening history caches
        SupabaseService.shared.clearAllListeningHistoryCaches()
        
        // Reload recent plays
        await loadRecentlyPlayed()
        
        let elapsed = Date().timeIntervalSince(startTime)
        
        // Post notification
        await MainActor.run {
            NotificationCenter.default.post(name: .recentPlaysUpdated, object: nil)
        }
    }
    
    /// SIMPLIFIED: Refresh recent plays without sync to prevent crashes
    func refreshRecentPlaysSimple() async {
        let startTime = Date()
        
        do {
            // Clear listening history caches
            SupabaseService.shared.clearAllListeningHistoryCaches()
            
            // Reload recent plays
            await loadRecentlyPlayed()
            
            let elapsed = Date().timeIntervalSince(startTime)
            
            // Post notification
            await MainActor.run {
                NotificationCenter.default.post(name: .recentPlaysUpdated, object: nil)
            }
        } catch {
            let elapsed = Date().timeIntervalSince(startTime)
        }
    }
    
    /// Get listening history for a specific profile with caching
    func getProfileListeningHistory(for profileId: String, forceRefresh: Bool = false) async -> [ListeningHistory]? {
        let cacheKey = "profile_\(profileId)"
        
        // Check if we have valid cached data
                if !forceRefresh,
           let cached = profileListeningHistoryCache[cacheKey],
            Date().timeIntervalSince(cached.timestamp) < profileCacheDuration {
            return cached.data
        }
        
        // No valid cache, return nil to trigger fresh load
        return nil
    }
    
    /// Cache listening history for a specific profile
    func cacheProfileListeningHistory(_ history: [ListeningHistory], for profileId: String) {
        let cacheKey = "profile_\(profileId)"
        profileListeningHistoryCache[cacheKey] = (data: history, timestamp: Date())
    }
    
    /// Update cache with new listening activity (for real-time updates)
    func updateCacheWithNewActivity(_ newHistory: ListeningHistory, for profileId: String) {
        let cacheKey = "profile_\(profileId)"
        
        if var existingCache = profileListeningHistoryCache[cacheKey] {
            // Add new activity to the beginning of the cache
            existingCache.data.insert(newHistory, at: 0)
            
            // Keep only the most recent 50 entries to prevent memory issues
            if existingCache.data.count > 50 {
                existingCache.data = Array(existingCache.data.prefix(50))
            }
            
            // Update timestamp to indicate fresh data
            existingCache.timestamp = Date()
            
            profileListeningHistoryCache[cacheKey] = existingCache
        } else {
            // Create new cache entry
            cacheProfileListeningHistory([newHistory], for: profileId)
        }
    }
    
    /// Force refresh cache for a specific profile (useful when you know data is stale)
    func forceRefreshProfileCache(for profileId: String) {
        clearProfileCache(for: profileId)
    }
    
    /// Clear cache for a specific profile
    func clearProfileCache(for profileId: String) {
        let cacheKey = "profile_\(profileId)"
        profileListeningHistoryCache.removeValue(forKey: cacheKey)
    }
    
    /// Clear all profile caches
    func clearAllProfileCaches() {
        profileListeningHistoryCache.removeAll()
    }
    
    /// Preload listening history for multiple profiles to make friend switching instant
    func preloadProfilesListeningHistory(_ profiles: [Profile]) async {
        await withTaskGroup(of: Void.self) { group in
            for profile in profiles {
                group.addTask {
                    // Only preload if we don't have recent cache
                    if await self.getProfileListeningHistory(for: profile.id) == nil {
                        await self.preloadProfileListeningHistory(profile)
                    }
                }
            }
        }
    }
    
    /// Preload listening history for a single profile
    private func preloadProfileListeningHistory(_ profile: Profile) async {
        do {
            guard let userId = UUID(uuidString: profile.id) else { return }
            
            // Fetch listening history for this profile
            let history = try await SupabaseService.shared.fetchListeningHistory(userId: userId, limit: 25)
            
            // Cache the result
            cacheProfileListeningHistory(history, for: profile.id)
        } catch {
            // Failed to preload profile data
        }
    }
    
    /// Clean up old cache entries to prevent memory issues
    func cleanupOldCacheEntries() {
        let now = Date()
        let keysToRemove = profileListeningHistoryCache.keys.filter { key in
            if let cached = profileListeningHistoryCache[key] {
                return now.timeIntervalSince(cached.timestamp) > profileCacheDuration * 2 // Remove entries older than 2x cache duration
            }
            return false
        }
        
        for key in keysToRemove {
            profileListeningHistoryCache.removeValue(forKey: key)
        }
    }
    
    /// Clear all caches to force fresh data
    private func clearAllCaches() {
        // Clear listening history cache for all users
        SupabaseService.shared.clearAllListeningHistoryCaches()
        
        // Clear local caches
        cachedFollowingActivity.removeAll()
        cachedRecentlyPlayed.removeAll()
        cachedFollowingUsers.removeAll()
        presentedFollowingUsers.removeAll()
        
        // Reset timestamps
        lastFeedFetch = nil
        lastRecentlyPlayedFetch = nil
        lastFollowingUsersFetch = nil
    }
    
    // MARK: - Helper Methods
    
    /// Check if there's any cached data available
    var hasAnyCachedData: Bool {
        return !cachedFollowingActivity.isEmpty || 
               !cachedRecentlyPlayed.isEmpty || 
               !cachedFollowingUsers.isEmpty
    }

    // MARK: - Carousel Visibility Filtering
    /// Determine if a user has ever tracked listening history (cached with TTL)
    private func hasEverTracked(userId: String) async -> Bool {
        // Always include invalid UUIDs as false (e.g., sample profile)
        guard let uuid = UUID(uuidString: userId) else { return false }
        if let cached = hasEverTrackedCache[userId], Date().timeIntervalSince(cached.timestamp) < hasEverTrackedCacheDuration {
            return cached.value
        }
        do {
            let count = try await supabaseService.getListeningHistoryCount(userId: uuid)
            let value = count > 0
            hasEverTrackedCache[userId] = (value: value, timestamp: Date())
            return value
        } catch {
            // On error, assume false to avoid showing empty users
            hasEverTrackedCache[userId] = (value: false, timestamp: Date())
            return false
        }
    }

    /// Apply carousel visibility rules:
    /// - Keep current user always
    /// - Exclude users with show_listening_activity == false
    /// - Exclude users who have never tracked (history count == 0)
    private func filterProfilesForCarousel(_ users: [Profile]) async -> [Profile] {
        #if DEBUG
        let __t_filter_start = CFAbsoluteTimeGetCurrent()
        #endif
        guard !users.isEmpty else { return users }
        let currentUserLower = authService.session?.user.id.uuidString.lowercased()

        // Early optimization: if we have too many users, limit processing to prevent hangs
        let processingLimit = 100
        let usersToProcess = users.count > processingLimit ? Array(users.prefix(processingLimit)) : users

        // Step 1: Pre-filter privacy and gather candidate UUIDs (exclude current user here; we will include later)
        var candidates: [Profile] = []
        var candidateUUIDs: [UUID] = []
        candidates.reserveCapacity(usersToProcess.count)
        for user in usersToProcess {
            if let currentId = currentUserLower, user.id.lowercased() == currentId {
                continue
            }
            if let show = user.privacy_settings?.show_listening_activity, show == false { continue }
            if let uuid = UUID(uuidString: user.id) {
                candidateUUIDs.append(uuid)
                candidates.append(user)
            }
        }
        #if DEBUG
        do {
            let currentMark = (currentUserLower != nil) ? 1 : 0
            print("[AvatarOrder] candidates: total=\(usersToProcess.count) after_privacy=\(candidates.count) currentIncluded=\(currentMark)")
            let sampleCand = candidates.prefix(10).map { user -> String in
                let name = user.display_name ?? user.username ?? "?"
                let id6 = String(user.id.prefix(6))
                return "\(name):\(id6)"
            }.joined(separator: ", ")
            if !sampleCand.isEmpty {
                print("[AvatarOrder] candidate sample: [\(sampleCand)]")
            }
        }
        #endif

        // If we don't yet have an authenticated session, bypass the has-ever-tracked gate
        // to avoid collapsing the carousel during startup/token races. We'll re-filter
        // on the next pass once the session is established.
        if authService.session == nil {
            var result: [Profile] = []
            if let currentId = currentUserLower, let me = usersToProcess.first(where: { $0.id.lowercased() == currentId }) {
                result.append(me)
            }
            result.append(contentsOf: candidates)
            let final = await ensureCurrentUserFirst(result)
            #if DEBUG
            let __ms_filter_total = (CFAbsoluteTimeGetCurrent() - __t_filter_start) * 1000
            print(String(format: "[AvatarOrder] Bypass hasTracked (no session). PERF Cache.filterProfilesForCarousel total: %.1f ms (in=%d, out=%d)", __ms_filter_total, usersToProcess.count, final.count))
            #endif
            return final
        }

        // Step 2: Batched query to determine which candidates have any listening history
        // Add timeout protection to prevent hangs
        var hasTrackedSet: Set<String> = []
        do {
            hasTrackedSet = try await withTimeout(seconds: 2.0) {
                try await self.supabaseService.getUsersWhoHaveTracked(userIds: candidateUUIDs)
            }
            #if DEBUG
            print("[AvatarOrder] Batched hasTracked query succeeded: candidates=\(candidateUUIDs.count) tracked=\(hasTrackedSet.count)")
            let trackedUsers = candidates.filter { hasTrackedSet.contains($0.id.lowercased()) }
            let missingUsers = candidates.filter { !hasTrackedSet.contains($0.id.lowercased()) }
            print("[AvatarOrder] hasTracked breakdown: tracked=\(trackedUsers.count) missing=\(missingUsers.count)")
            let sampleTracked = trackedUsers.prefix(10).map { user -> String in
                let name = user.display_name ?? user.username ?? "?"
                let id6 = String(user.id.prefix(6))
                return "\(name):\(id6)"
            }.joined(separator: ", ")
            if !sampleTracked.isEmpty { print("[AvatarOrder] tracked sample: [\(sampleTracked)]") }
            let sampleMissing = missingUsers.prefix(10).map { user -> String in
                let name = user.display_name ?? user.username ?? "?"
                let id6 = String(user.id.prefix(6))
                return "\(name):\(id6)"
            }.joined(separator: ", ")
            if !sampleMissing.isEmpty { print("[AvatarOrder] missing sample: [\(sampleMissing)]") }
            #endif
        } catch {
            #if DEBUG
            print("[AvatarOrder] Batched hasTracked query failed: \(error.localizedDescription)")
            #endif
            // Don't try fallback - just bypass the filter to prevent avatar collapse
            var result: [Profile] = []
            if let currentId = currentUserLower, let me = usersToProcess.first(where: { $0.id.lowercased() == currentId }) {
                result.append(me)
            }
            result.append(contentsOf: candidates)
            let final = await ensureCurrentUserFirst(result)
            #if DEBUG
            let __ms_filter_total = (CFAbsoluteTimeGetCurrent() - __t_filter_start) * 1000
            print(String(format: "[AvatarOrder] Query failed bypass applied. PERF Cache.filterProfilesForCarousel total: %.1f ms (in=%d, out=%d)", __ms_filter_total, usersToProcess.count, final.count))
            #endif
            return final
        }
        
        // Step 2.5: Safety fallback - if batched query returns no results but we have many candidates,
        // this likely indicates a session/RLS issue. Bypass the filter to prevent avatar collapse.
        if hasTrackedSet.isEmpty && candidates.count > 10 {
            #if DEBUG
            print("[AvatarOrder] Safety bypass: batched query returned 0 results for \(candidates.count) candidates, likely session issue")
            #endif
            var result: [Profile] = []
            if let currentId = currentUserLower, let me = usersToProcess.first(where: { $0.id.lowercased() == currentId }) {
                result.append(me)
            }
            result.append(contentsOf: candidates)
            let final = await ensureCurrentUserFirst(result)
            #if DEBUG
            let __ms_filter_total = (CFAbsoluteTimeGetCurrent() - __t_filter_start) * 1000
            print(String(format: "[AvatarOrder] Safety bypass applied. PERF Cache.filterProfilesForCarousel total: %.1f ms (in=%d, out=%d)", __ms_filter_total, usersToProcess.count, final.count))
            #endif
            return final
        }

        // Step 3: Build final list; include current user and any candidate in hasTrackedSet
        var result: [Profile] = []
        if let currentId = currentUserLower, let me = usersToProcess.first(where: { $0.id.lowercased() == currentId }) {
            result.append(me)
        }
        for user in candidates {
            if hasTrackedSet.contains(user.id.lowercased()) {
                result.append(user)
                // Update TTL cache entry for future fast path
                hasEverTrackedCache[user.id] = (value: true, timestamp: Date())
            } else {
                hasEverTrackedCache[user.id] = (value: false, timestamp: Date())
            }
        }

        // Ensure current user remains first if present
        let final = await ensureCurrentUserFirst(result)
        #if DEBUG
        let __ms_filter_total = (CFAbsoluteTimeGetCurrent() - __t_filter_start) * 1000
        print(String(format: "PERF Cache.filterProfilesForCarousel total: %.1f ms (in=%d, out=%d)", __ms_filter_total, usersToProcess.count, final.count))
        #endif
        return final
    }
    
                private func fetchRecentReposts(userIds: [String]) async throws -> [Repost] {
        do {
            let client = SupabaseService.shared.client
            let reposts: [Repost] = try await client.database
                .from("reposts")
                .select("id, user_id, content_type, content_id, created_at, user:profiles!user_id(*)")
                .in("user_id", values: userIds)
                .order("created_at", ascending: false)
                .limit(50)
                .execute()
                .value

            // Enrich with content in parallel
            let enriched: [Repost] = await withTaskGroup(of: Repost?.self, returning: [Repost].self) { group in
                for repost in reposts {
                    group.addTask {
                        switch repost.contentType {
                        case .review:
                            if let review = try? await UnifiedReviewService.shared.fetchReviewById(repost.contentId) {
                                return Repost(id: repost.id, userId: repost.userId, contentType: repost.contentType, contentId: repost.contentId, createdAt: repost.createdAt, content: review, discovery: nil, comment: nil, discoveryComment: nil, user: repost.user)
                            }
                        case .discovery:
                            if let disc = try? await DiscoveryService.shared.fetchDiscoveryById(repost.contentId) {
                                return Repost(id: repost.id, userId: repost.userId, contentType: repost.contentType, contentId: repost.contentId, createdAt: repost.createdAt, content: nil, discovery: disc, comment: nil, discoveryComment: nil, user: repost.user)
                            }
                        case .comment:
                            // Skip comments for home feed for now
                           break
                        }
                        return nil
                    }
                }

                var results: [Repost] = []
                for await result in group {
                    if let result = result {
                        results.append(result)
                    }
                }
                return results
            }
            
            return enriched
        } catch {
            return []
        }
    }
    
            private func processActivityFeed(
        history: [ListeningHistory],
        reviews: [UserFavorite],
        discoveries: [Discovery],
        reposts: [Repost],
        userIdsToFetch: [String]
    ) async -> [FeedItem] {
        // Process and combine all feed items
        var feedItems: [FeedItem] = []
        
        // Add listening history
        for item in history {
            feedItems.append(.listening(item))
        }
        
        // Add reviews
        for review in reviews {
            if let profile = review.user {
                feedItems.append(.review(review, profile))
            }
        }
        
        // Discovery items removed (reviews-only)
        
        // Add scenario posts from friends/self
        do {
            let scenarios = try await ScenarioService.shared.fetchFriendScenarios(limit: 30)
            for sc in scenarios {
                feedItems.append(.scenario(sc))
            }
        } catch {
            // Ignore scenario failures to keep feed resilient
        }
        
        // Add reposts
        for repost in reposts {
            feedItems.append(.repost(repost))
        }
        
        // Sort by timestamp (most recent first)
        var sorted = feedItems.sorted { item1, item2 in
            let timestamp1 = getTimestamp(for: item1)
            let timestamp2 = getTimestamp(for: item2)
            return timestamp1 > timestamp2
        }
        
        // No sample items to remove
        
        return sorted
    }
    
    private func getTimestamp(for item: FeedItem) -> Date {
        switch item {
        case .listening(let history):
            return history.timestamp
        case .review(let review, _):
            return review.createdAt
        case .discovery(let discovery, _):
            return discovery.createdAt
        case .scenario(let scenarioWithStats):
            return scenarioWithStats.scenario.createdAt
        case .repost(let repost):
            return repost.createdAt
        }
    }
}

// MARK: - Carousel Freeze/Unfreeze and Sync
extension HomeViewCacheManager {
    /// Freeze the current avatar carousel order. Subsequent data refreshes will not reorder it.
    func freezeCarouselOrder() {
        guard !isCarouselOrderFrozen else { return }
        isCarouselOrderFrozen = true
        // Take a snapshot of the current cached order
        presentedFollowingUsers = cachedFollowingUsers
        // Persist the presented snapshot for instant restore on next launch
        if let uid = authService.session?.user.id.uuidString ?? lastKnownUserId {
            cacheService.save(object: presentedFollowingUsers, for: "homeview_presented_following_users_snapshot_\(uid)")
            // Remember last-known user id for pre-auth restores
            lastKnownUserId = uid
        }
        #if DEBUG
        debugLogCurrentOrders(reason: "freezeCarouselOrder")
        #endif
    }
    /// Unfreeze the avatar carousel and present the current cached order.
    func unfreezeCarouselOrder() {
        isCarouselOrderFrozen = false
        presentedFollowingUsers = cachedFollowingUsers
        // Update persisted snapshot to reflect the latest presented order
        if let uid = authService.session?.user.id.uuidString ?? lastKnownUserId, !presentedFollowingUsers.isEmpty {
            cacheService.save(object: presentedFollowingUsers, for: "homeview_presented_following_users_snapshot_\(uid)")
        }
        #if DEBUG
        debugLogCurrentOrders(reason: "unfreezeCarouselOrder")
        #endif
    }
    /// Keep presented users in sync with cached data while preserving order if frozen.
    func syncPresentedUsersFromCached() {
        if isCarouselOrderFrozen {
            // If cache is temporarily empty during a refresh, keep the current snapshot
            guard !cachedFollowingUsers.isEmpty else {
                #if DEBUG
                debugLogCurrentOrders(reason: "syncPresentedUsersFromCached(frozen-keep-snapshot)")
                #endif
                return
            }
            // Keep the same order of IDs that were already presented, but update their structs from cache.
            let cacheById = Dictionary(uniqueKeysWithValues: cachedFollowingUsers.map { ($0.id.lowercased(), $0) })
            var updated: [Profile] = []
            updated.reserveCapacity(presentedFollowingUsers.count)
            for user in presentedFollowingUsers {
                let key = user.id.lowercased()
                if let fresh = cacheById[key] {
                    updated.append(fresh)
                }
                // If user disappeared from cache (privacy/filter) we drop it from the presented list.
            }
            presentedFollowingUsers = updated
        } else {
            presentedFollowingUsers = cachedFollowingUsers
        }
        // Persist the presented snapshot so first paint on next launch is instant
        if let uid = authService.session?.user.id.uuidString ?? lastKnownUserId, !presentedFollowingUsers.isEmpty {
            cacheService.save(object: presentedFollowingUsers, for: "homeview_presented_following_users_snapshot_\(uid)")
            // Update last-known user id when possible
            lastKnownUserId = uid
        }
        #if DEBUG
        debugLogCurrentOrders(reason: isCarouselOrderFrozen ? "syncPresentedUsersFromCached(frozen)" : "syncPresentedUsersFromCached(live)")
        #endif
    }
    /// Print a concise snapshot of avatar ordering for diagnosis
    func debugLogCurrentOrders(reason: String, limit: Int = 12) {
        #if DEBUG
        func row(_ u: Profile) -> String {
            let hasRing = NewMusicIndicatorService.shared.hasNewMusic(for: u.id)
            let lastViewed = NewMusicIndicatorService.shared.getLastViewedTime(for: u.id)
            let lastViewedMins: Int = lastViewed == Date.distantPast ? -1 : Int(Date().timeIntervalSince(lastViewed) / 60)
            let custom = HomeViewCacheManager.hasRealCustomAvatar(u)
            let name = u.display_name ?? u.username ?? "(unknown)"
            let ring = hasRing ? "🔵" : "⚪"
            let customMark = custom ? "⭐" : "·"
            return "\(ring)\(customMark) \(name) [id=\(u.id.prefix(6)).. lastViewed=\(lastViewedMins)m]"
        }
        print("[AvatarOrder][\(reason)] presented=\(presentedFollowingUsers.count) cached=\(cachedFollowingUsers.count) frozen=\(isCarouselOrderFrozen)")
        let p = presentedFollowingUsers.prefix(limit)
        if !p.isEmpty {
            print("[AvatarOrder][presented top] ->")
            for (i,u) in p.enumerated() { print(String(format: "%2d. %@", i+1, row(u))) }
        } else {
            print("[AvatarOrder][presented top] (empty)")
        }
        let c = cachedFollowingUsers.prefix(limit)
        if !c.isEmpty {
            print("[AvatarOrder][cached    top] ->")
            for (i,u) in c.enumerated() { print(String(format: "%2d. %@", i+1, row(u))) }
        } else {
            print("[AvatarOrder][cached    top] (empty)")
        }
        #endif
    }
}

// MARK: - Timeout Helper
// Note: withTimeout function is now in AsyncUtils.swift
