import Foundation
import Combine

/// PHASE 2 OPTIMIZATION: Ultra-fast HomeView caching for instant tab switching
@MainActor
class HomeViewCacheManager: ObservableObject {
    static let shared = HomeViewCacheManager()
    
    // Cached feed data
    @Published var cachedFollowingActivity: [FeedItem] = []
    @Published var cachedRecentlyPlayed: [Song] = []
    @Published var cachedFollowingUsers: [Profile] = []
    
    // Loading states
    @Published var isFeedLoading = false
    @Published var isRecentlyPlayedLoading = false
    
    // Cache timestamps
    private var lastFeedFetch: Date?
    private var lastRecentlyPlayedFetch: Date?
    private var lastFollowingUsersFetch: Date?
    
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
    
    private init() {
        // Load cached data immediately
        loadCachedData()
    }
    
    // MARK: - Feed Data Management
    
    func getFollowingActivity() async -> [FeedItem] {
        // Return cached if available and fresh
        if !cachedFollowingActivity.isEmpty,
           let lastFetch = lastFeedFetch,
           Date().timeIntervalSince(lastFetch) < feedCacheDuration {
            print("🚀 [HomeViewCache] Using cached feed data (\(cachedFollowingActivity.count) items)")
            return cachedFollowingActivity
        }
        
        // Load fresh data in background
        Task.detached(priority: .background) {
            await self.loadFollowingActivity()
        }
        
        // Return cached data immediately (even if stale) for instant UI
        return cachedFollowingActivity
    }
    
    private func loadFollowingActivity() async {
        guard !isFeedLoading else { return }
        isFeedLoading = true
        
        do {
            let startTime = Date()
            
            // Use shared data manager for following users (much faster)
            let followingUsers = await sharedDataManager.getFollowingUsers()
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
                        print("⚠️ [HomeViewCache] History fetch failed: \(error)")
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
                        print("⚠️ [HomeViewCache] Reviews fetch failed: \(error)")
                        return ("reviews", [])
                    }
                }
                
                group.addTask {
                    do {
                        let discoveries = try await withTimeout(seconds: 3) {
                            try await DiscoveryService.shared.fetchDiscoveries(limit: 30, currentUserId: AuthService.shared.session?.user.id)
                        }
                        return ("discoveries", discoveries)
                    } catch {
                        print("⚠️ [HomeViewCache] Discoveries fetch failed: \(error)")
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
                        print("⚠️ [HomeViewCache] Reposts fetch failed: \(error)")
                        return ("reposts", [])
                    }
                }
                
                var results: [String: Any?] = [:]
                for await (key, value) in group {
                    results[key] = value
                }
                
                let history = results["history"] as? [ListeningHistory] ?? []
                let reviews = results["reviews"] as? [UserFavorite] ?? []
                let discoveries = results["discoveries"] as? [Discovery] ?? []
                let reposts = results["reposts"] as? [Repost] ?? []
                
                return (history, reviews, discoveries, reposts)
            }
            
            // Process feed items
            let processedFeed = await processActivityFeed(
                history: allHistory,
                reviews: allReviews,
                discoveries: discoveries,
                reposts: reposts,
                userIdsToFetch: userIdsToFetch
            )
            
            // Update cache
            await MainActor.run {
                self.cachedFollowingActivity = processedFeed
                self.lastFeedFetch = Date()
            }
            
            // Cache the processed feed
            cacheService.save(object: processedFeed, for: "homeview_feed_cache")
            
            let loadTime = Date().timeIntervalSince(startTime)
            print("🚀 [HomeViewCache] Feed loaded in \(loadTime)s (\(processedFeed.count) items)")
            
        } catch {
            print("❌ [HomeViewCache] Failed to load feed: \(error)")
        }
        
        isFeedLoading = false
    }
    
    // MARK: - Recently Played Management
    
    func getRecentlyPlayed() async -> [Song] {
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
        
        // Return cached data immediately
        return cachedRecentlyPlayed
    }
    
    private func loadRecentlyPlayed() async {
        guard !isRecentlyPlayedLoading else { return }
        isRecentlyPlayedLoading = true
        
        do {
            let songs = try await withTimeout(seconds: 2) {
                try await MusicServiceManager.shared.getRecentlyPlayed(limit: 10)
            }
            
            await MainActor.run {
                self.cachedRecentlyPlayed = songs
                self.lastRecentlyPlayedFetch = Date()
            }
            
            // Cache the recently played
            cacheService.save(object: songs, for: "homeview_recently_played_cache")
            
            print("🚀 [HomeViewCache] Recently played loaded (\(songs.count) songs)")
            
        } catch {
            print("❌ [HomeViewCache] Failed to load recently played: \(error)")
        }
        
        isRecentlyPlayedLoading = false
    }
    
    // MARK: - Following Users Management
    
    func getFollowingUsers() async -> [Profile] {
        // Return cached if available and fresh
        if !cachedFollowingUsers.isEmpty,
           let lastFetch = lastFollowingUsersFetch,
           Date().timeIntervalSince(lastFetch) < followingUsersCacheDuration {
            return cachedFollowingUsers
        }
        
        // Load and sort following users with current user first
        let sortedUsers = await loadAndSortFollowingUsers()
        
        await MainActor.run {
            self.cachedFollowingUsers = sortedUsers
            self.lastFollowingUsersFetch = Date()
        }
        
        // Cache the following users
        cacheService.save(object: sortedUsers, for: "homeview_following_users_cache")
        
        // Final verification: ensure current user is first
        if let firstUser = sortedUsers.first,
           firstUser.id != authService.session?.user.id.uuidString {
            print("⚠️ [HomeViewCache] Current user is not first! Reordering...")
            // Find current user and move to front
            if let currentUserIndex = sortedUsers.firstIndex(where: { $0.id == authService.session?.user.id.uuidString }) {
                var reorderedUsers = sortedUsers
                let currentUser = reorderedUsers.remove(at: currentUserIndex)
                reorderedUsers.insert(currentUser, at: 0)
                
                // Update cache with reordered list
                await MainActor.run {
                    self.cachedFollowingUsers = reorderedUsers
                }
                cacheService.save(object: reorderedUsers, for: "homeview_following_users_cache")
                
                print("🎵 [HomeViewCache] Reordered list - current user is now first")
                return reorderedUsers
            }
        }
        
        return sortedUsers
    }
    
    func loadAndSortFollowingUsers() async -> [Profile] {
        do {
            // Get following users
            let followingUsers = try await relationshipService.fetchFollowing(for: authService.session?.user.id ?? UUID())
            
            // Get current user profile
            guard let currentProfile = try? await profileService.fetchCurrentUserProfileAsync() else {
                return followingUsers
            }
            
            // Combine all users (current user + following users)
            var allUsers = [currentProfile]
            allUsers.append(contentsOf: followingUsers)
            
            // Safety check: ensure current user is always in the list
            if !allUsers.contains(where: { $0.id == currentProfile.id }) {
                allUsers.insert(currentProfile, at: 0)
                print("🎵 [HomeViewCache] Added current user to list (safety check)")
            }
            
            print("🎵 [HomeViewCache] Combined \(allUsers.count) users for sorting")
            
            // Get recent activity for sorting
            let userIds = allUsers.compactMap { UUID(uuidString: $0.id) }
            let recentActivity = try await listeningHistoryService.getRecentActivityForUsers(userIds: userIds)
            
            // Group activity by user and count recent plays (last 7 days)
            let sevenDaysAgo = Date().addingTimeInterval(-7 * 24 * 60 * 60)
            var userActivityCounts: [String: Int] = [:]
            
            for activity in recentActivity {
                if activity.timestamp > sevenDaysAgo {
                    let userId = activity.userId.uuidString
                    userActivityCounts[userId, default: 0] += 1
                }
            }
            
            // Separate current user from others for sorting
            let currentUser = allUsers.first { $0.id == authService.session?.user.id.uuidString }
            let otherUsers = allUsers.filter { $0.id != authService.session?.user.id.uuidString }
            
            print("🎵 [HomeViewCache] Current user ID: \(authService.session?.user.id.uuidString ?? "nil")")
            print("🎵 [HomeViewCache] Found current user: \(currentUser?.display_name ?? currentUser?.username ?? "nil")")
            print("🎵 [HomeViewCache] Other users count: \(otherUsers.count)")
            
            // Sort only the other users (current user will be added back first)
            let sortedOtherUsers = otherUsers.sorted { user1, user2 in
                // First priority: users with new music indicators (blue circles)
                let hasNewMusic1 = NewMusicIndicatorService.shared.hasNewMusic(for: user1.id)
                let hasNewMusic2 = NewMusicIndicatorService.shared.hasNewMusic(for: user2.id)
                
                if hasNewMusic1 != hasNewMusic2 {
                    return hasNewMusic1 && !hasNewMusic2
                }
                
                // Second priority: activity count (most active first)
                let count1 = userActivityCounts[user1.id] ?? 0
                let count2 = userActivityCounts[user2.id] ?? 0
                
                if count1 != count2 {
                    return count1 > count2
                }
                
                // Third priority: users with profile pictures
                let hasAvatar1 = user1.avatar_url != nil && !user1.avatar_url!.isEmpty
                let hasAvatar2 = user2.avatar_url != nil && !user2.avatar_url!.isEmpty
                
                if hasAvatar1 != hasAvatar2 {
                    return hasAvatar1 && !hasAvatar2
                }
                
                // Final priority: most recent activity
                let user1RecentActivity = recentActivity.filter { $0.userId.uuidString == user1.id }.max { $0.timestamp < $1.timestamp }
                let user2RecentActivity = recentActivity.filter { $0.userId.uuidString == user2.id }.max { $0.timestamp < $1.timestamp }
                
                let timestamp1 = user1RecentActivity?.timestamp ?? Date.distantPast
                let timestamp2 = user2RecentActivity?.timestamp ?? Date.distantPast
                
                return timestamp1 > timestamp2
            }
            
            // Combine: current user first, then sorted other users
            var finalSortedUsers: [Profile] = []
            if let currentUser = currentUser {
                finalSortedUsers.append(currentUser)
                print("🎵 [HomeViewCache] Added current user first: \(currentUser.display_name ?? currentUser.username ?? "Unknown")")
            } else {
                print("⚠️ [HomeViewCache] No current user found!")
            }
            finalSortedUsers.append(contentsOf: sortedOtherUsers)
            
            // Manual check: ensure Jack Cook is always first if he's in the list
            if let jackCookIndex = finalSortedUsers.firstIndex(where: { 
                $0.display_name?.contains("Jack") == true || 
                $0.username?.contains("jack") == true 
            }) {
                if jackCookIndex != 0 {
                    print("🎵 [HomeViewCache] Moving Jack Cook to first position")
                    let jackCook = finalSortedUsers.remove(at: jackCookIndex)
                    finalSortedUsers.insert(jackCook, at: 0)
                }
            }
            
            print("🎵 [HomeViewCache] Final sorted \(finalSortedUsers.count) users")
            for (index, user) in finalSortedUsers.prefix(5).enumerated() {
                let hasNewMusic = NewMusicIndicatorService.shared.hasNewMusic(for: user.id)
                let isCurrentUser = user.id == authService.session?.user.id.uuidString
                print("🎵 [HomeViewCache] \(index + 1). \(user.display_name ?? user.username ?? "Unknown") - New music: \(hasNewMusic), Current user: \(isCurrentUser)")
            }
            
            // Verify current user is first
            if let firstUser = finalSortedUsers.first {
                let isFirstUserCurrent = firstUser.id == authService.session?.user.id.uuidString
                print("🎵 [HomeViewCache] First user is current user: \(isFirstUserCurrent)")
            }
            
            // Update the cached users
            await MainActor.run {
                self.cachedFollowingUsers = finalSortedUsers
                self.lastFollowingUsersFetch = Date()
            }
            
            // Cache the following users
            cacheService.save(object: finalSortedUsers, for: "homeview_following_users_cache")
            
            // Final verification: ensure current user is first
            if let firstUser = finalSortedUsers.first,
               firstUser.id != authService.session?.user.id.uuidString {
                print("⚠️ [HomeViewCache] Current user is not first! Reordering...")
                // Find current user and move to front
                if let currentUserIndex = finalSortedUsers.firstIndex(where: { $0.id == authService.session?.user.id.uuidString }) {
                    var reorderedUsers = finalSortedUsers
                    let currentUser = reorderedUsers.remove(at: currentUserIndex)
                    reorderedUsers.insert(currentUser, at: 0)
                    
                    // Update cache with reordered list
                    await MainActor.run {
                        self.cachedFollowingUsers = reorderedUsers
                    }
                    cacheService.save(object: reorderedUsers, for: "homeview_following_users_cache")
                    
                    print("🎵 [HomeViewCache] Reordered list - current user is now first")
                    return reorderedUsers
                }
            }
            
            return finalSortedUsers
        } catch {
            print("❌ [HomeViewCache] Error sorting users by activity: \(error)")
            return []
        }
    }
    
    // MARK: - Cache Management
    
    private func loadCachedData() {
        // Load cached feed
        if let cachedFeed: [FeedItem] = cacheService.load(type: [FeedItem].self, for: "homeview_feed_cache") {
            cachedFollowingActivity = cachedFeed
            print("🚀 [HomeViewCache] Loaded cached feed (\(cachedFeed.count) items)")
        }
        
        // Load cached recently played
        if let cachedSongs: [Song] = cacheService.load(type: [Song].self, for: "homeview_recently_played_cache") {
            cachedRecentlyPlayed = cachedSongs
            print("🚀 [HomeViewCache] Loaded cached recently played (\(cachedSongs.count) songs)")
        }
        
        // Load cached following users
        if let cachedUsers: [Profile] = cacheService.load(type: [Profile].self, for: "homeview_following_users_cache") {
            cachedFollowingUsers = cachedUsers
            print("🚀 [HomeViewCache] Loaded cached following users (\(cachedUsers.count) users)")
        }
    }
    
    func invalidateFeedCache() {
        cachedFollowingActivity = []
        lastFeedFetch = nil
        cacheService.remove(for: "homeview_feed_cache")
    }
    
    func invalidateRecentlyPlayedCache() {
        cachedRecentlyPlayed = []
        lastRecentlyPlayedFetch = nil
        cacheService.remove(for: "homeview_recently_played_cache")
    }
    
    func invalidateAllCaches() {
        invalidateFeedCache()
        invalidateRecentlyPlayedCache()
        invalidateFollowingUsersCache()
    }
    
    func invalidateFollowingUsersCache() {
        cachedFollowingUsers = []
        lastFollowingUsersFetch = nil
        cacheService.remove(for: "homeview_following_users_cache")
    }
    
    // MARK: - Helper Methods
    
    private func fetchRecentReposts(userIds: [String]) async throws -> [Repost] {
        // Implement repost fetching with timeout
        return []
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
        
        // Add discoveries
        for discovery in discoveries {
            if let profile = discovery.user {
                feedItems.append(.discovery(discovery, profile))
            }
        }
        
        // Add reposts
        for repost in reposts {
            feedItems.append(.repost(repost))
        }
        
        // Sort by timestamp (most recent first)
        return feedItems.sorted { item1, item2 in
            let timestamp1 = getTimestamp(for: item1)
            let timestamp2 = getTimestamp(for: item2)
            return timestamp1 > timestamp2
        }
    }
    
    private func getTimestamp(for item: FeedItem) -> Date {
        switch item {
        case .listening(let history):
            return history.timestamp
        case .review(let review, _):
            return review.createdAt
        case .discovery(let discovery, _):
            return discovery.createdAt
        case .repost(let repost):
            return repost.createdAt
        }
    }
}

// MARK: - Timeout Helper
// Note: withTimeout function is now in AsyncUtils.swift 