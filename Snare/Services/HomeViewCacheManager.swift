import Foundation
import Combine
import SwiftUI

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
        
        // Force refresh of following users cache on app start to ensure correct ordering
        Task {
            // Wait for auth service to be ready with multiple retries
            var retryCount = 0
            let maxRetries = 5
            
            while retryCount < maxRetries {
                if authService.session?.user.id != nil {
                    print("✅ [HomeViewCache] Auth service ready after \(retryCount) retries")
                    break
                }
                
                print("⏳ [HomeViewCache] Waiting for auth service to be ready (attempt \(retryCount + 1)/\(maxRetries))")
                try? await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds
                retryCount += 1
            }
            
            // Force refresh regardless of auth service status
            await self.loadAndSortFollowingUsers(forceRefresh: true)
        }
    }
    
    // MARK: - Feed Data Management
    
    func getFollowingActivity(forceRefresh: Bool = false) async -> [FeedItem] {
        // If force refresh is requested, load fresh data in background but return cached immediately
        if forceRefresh {
            // Start loading fresh data in background
            Task.detached(priority: .background) {
                await self.loadFollowingActivity()
            }
            // Return cached data immediately (even if stale) for instant UI
            return cachedFollowingActivity
        }
        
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
        // Don't set loading state if we already have cached data (prevents feed from disappearing)
        let shouldSetLoading = cachedFollowingActivity.isEmpty
        if shouldSetLoading {
            guard !isFeedLoading else { return }
            isFeedLoading = true
        }
        
        do {
            let startTime = Date()
            
            // Use shared data manager for following users (much faster)
            var followingUsers = await sharedDataManager.getFollowingUsers()
            
            // Add sample profile for new users during onboarding
            if let userId = authService.session?.user.id {
                let firstReviewDone = UserDefaults.standard.bool(forKey: "first_review_completed_\(userId.uuidString)")
                let hasRealFollowings = !followingUsers.filter { $0.id != SampleContent.sampleUserId }.isEmpty
                
                // Only add sample profile if tutorial not completed AND user has no real followings
                if !firstReviewDone && !hasRealFollowings && !followingUsers.contains(where: { $0.id == SampleContent.sampleUserId }) {
                    followingUsers.append(SampleContent.sampleProfile)
                    print("🎯 [HomeViewCache] Added Snare sample profile to following users for onboarding")
                } else if hasRealFollowings || firstReviewDone {
                    print("🎯 [HomeViewCache] NOT adding sample profile - user has real followings (\(hasRealFollowings)) or tutorial completed (\(firstReviewDone))")
                }
            }
            // If brand-new user (no real followings) return empty feed immediately
            let realFollowings = followingUsers.filter { $0.id != SampleContent.sampleUserId }
            if realFollowings.isEmpty { // brand-new
                print("🎯 [HomeViewCache] Brand-new user – skipping activity fetch")
                
                // Check if we need to add sample data for new users
                var feedData: [FeedItem] = []
                if let userId = authService.session?.user.id {
                    let firstReviewDone = UserDefaults.standard.bool(forKey: "first_review_completed_\(userId.uuidString)")
                    let showFirstReviewPrompt = !firstReviewDone
                    
                    print("🎯 [HomeViewCache] Brand-new user sample data check:")
                    print("  - userId: \(userId)")
                    print("  - firstReviewDone: \(firstReviewDone)")
                    print("  - showFirstReviewPrompt: \(showFirstReviewPrompt)")
                    
                    if showFirstReviewPrompt {
                        feedData = SampleContent.items
                        print("🎯 [HomeViewCache] ✅ Added sample content for brand-new user (\(SampleContent.items.count) items)")
                    } else {
                        print("🎯 [HomeViewCache] ❌ NOT adding sample content (tutorial completed)")
                    }
                } else {
                    print("🎯 [HomeViewCache] ❌ No userId found for brand-new user")
                }
                
                await MainActor.run {
                    self.cachedFollowingActivity = feedData
                    self.cachedRecentlyPlayed = SampleContent.sampleSongs
                    self.lastFeedFetch = Date()
                }
                // Remove any stale per-user cache that might linger
                cacheService.remove(for: key("homeview_feed_cache"))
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
                            try await DiscoveryService.shared.fetchDiscoveriesFromUsers(
                                userIdsToFetch.compactMap(UUID.init),
                                currentUserId: AuthService.shared.session?.user.id
                            )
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
            cacheService.save(object: processedFeed, for: key("homeview_feed_cache"))
            
            let loadTime = Date().timeIntervalSince(startTime)
            print("🚀 [HomeViewCache] Feed loaded in \(loadTime)s (\(processedFeed.count) items)")
            
        } catch {
            print("❌ [HomeViewCache] Failed to load feed: \(error)")
        }
        
        // Only reset loading state if we set it
        if shouldSetLoading {
            isFeedLoading = false
        }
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
        guard !isRecentlyPlayedLoading else { return }
        
        // Don't load recently played if user is not authenticated
        guard AuthService.shared.session != nil else { 
            print("🔒 [HomeViewCache] Skipping loadRecentlyPlayed - user not authenticated")
            return 
        }
        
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
            cacheService.save(object: songs, for: key("homeview_recently_played_cache"))
            
            print("🚀 [HomeViewCache] Recently played loaded (\(songs.count) songs)")
            
        } catch {
            print("❌ [HomeViewCache] Failed to load recently played: \(error)")
        }
        
        isRecentlyPlayedLoading = false
    }
    
    // MARK: - Centralized Data Updates
    
    /// CENTRALIZED: Single method to update all recent plays data across the app
    func updateRecentPlaysData() async {
        // Prevent multiple simultaneous updates
        guard !isRecentlyPlayedLoading else { 
            print("🔄 [HomeViewCache] Recent plays update already in progress, skipping")
            return 
        }
        
        print("🔄 [HomeViewCache] Starting centralized recent plays update")
        
        // Update the cache
        await loadRecentlyPlayed()
        
        // Post notification for other components to update
        await MainActor.run {
            NotificationCenter.default.post(name: .recentPlaysUpdated, object: nil)
        }
        
        print("🔄 [HomeViewCache] Centralized recent plays update completed")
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
        // Return cached if available and fresh, but ensure current user is first
        if !cachedFollowingUsers.isEmpty,
           let lastFetch = lastFollowingUsersFetch,
           Date().timeIntervalSince(lastFetch) < followingUsersCacheDuration {
            // Always re-sort the cached list in-memory to reflect latest blue-ring/avatar/lastViewed changes
            let resorted = await resortUsers(cachedFollowingUsers)
            let correctedUsers = await ensureCurrentUserFirst(resorted)
            
            // Update cache if order changed
            if correctedUsers != cachedFollowingUsers {
                await MainActor.run {
                    self.cachedFollowingUsers = correctedUsers
                    NotificationCenter.default.post(name: .followingUsersUpdated, object: nil)
                }
                cacheService.save(object: correctedUsers, for: key("homeview_following_users_cache"))
            }
            return correctedUsers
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
                NotificationCenter.default.post(name: .followingUsersUpdated, object: nil)
            }
            cacheService.save(object: finalUsers, for: key("homeview_following_users_cache"))
        }
        
        return finalUsers
    }
    
    func loadAndSortFollowingUsers(forceRefresh: Bool = false) async -> [Profile] {
        // If not force refresh, return cached if available and fresh
        if !forceRefresh,
           !cachedFollowingUsers.isEmpty,
           let lastFetch = lastFollowingUsersFetch,
           Date().timeIntervalSince(lastFetch) < followingUsersCacheDuration {
            return cachedFollowingUsers
        }
        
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
            
            // Safety check: ensure current user is always in the list (case-insensitive comparison)
            if !allUsers.contains(where: { $0.id.lowercased() == currentProfile.id.lowercased() }) {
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
            
            // CRITICAL: Ensure current user is always first, regardless of any other sorting
            guard let currentUserId = authService.session?.user.id.uuidString else {
                print("❌ [HomeViewCache] No current user ID found - cannot ensure proper ordering")
                return allUsers
            }
            
            // Find current user and separate from others (case-insensitive comparison)
            let currentUser = allUsers.first { $0.id.lowercased() == currentUserId.lowercased() }
            let otherUsers = allUsers.filter { $0.id.lowercased() != currentUserId.lowercased() }
            
            print("🎵 [HomeViewCache] Current user ID: \(currentUserId)")
            print("🎵 [HomeViewCache] Found current user: \(currentUser?.display_name ?? currentUser?.username ?? "nil")")
            print("🎵 [HomeViewCache] Other users count: \(otherUsers.count)")
            
            // Sort only the other users (current user will be added back first)
            var sortedOtherUsers = otherUsers.sorted { user1, user2 in
                // Priority 1 & 2: Combine blue ring and avatar presence
                // Ranking logic:
                // rank = (hasNewMusic ? 0 : 2) + (hasAvatar ? 0 : 1)
                let hasNewMusic1 = NewMusicIndicatorService.shared.hasNewMusic(for: user1.id)
                let hasNewMusic2 = NewMusicIndicatorService.shared.hasNewMusic(for: user2.id)
                let hasAvatar1 = user1.avatar_url != nil && !user1.avatar_url!.isEmpty
                let hasAvatar2 = user2.avatar_url != nil && !user2.avatar_url!.isEmpty
                let rank1 = (hasNewMusic1 ? 0 : 2) + (hasAvatar1 ? 0 : 1)
                let rank2 = (hasNewMusic2 ? 0 : 2) + (hasAvatar2 ? 0 : 1)
                if rank1 != rank2 {
                    return rank1 < rank2
                }
                // If ranks are equal, fall back to secondary logic
                // Second priority: last viewed time (least recently viewed first)
                let lastViewed1 = NewMusicIndicatorService.shared.getLastViewedTime(for: user1.id)
                let lastViewed2 = NewMusicIndicatorService.shared.getLastViewedTime(for: user2.id)
                
                // Users who haven't been viewed recently (or never viewed) should come first
                if lastViewed1 != lastViewed2 {
                    let result = lastViewed1 < lastViewed2
                    print("🎵 [HomeViewCache] Last viewed priority: \(user1.display_name ?? user1.username ?? "Unknown") (\(lastViewed1)) vs \(user2.display_name ?? user2.username ?? "Unknown") (\(lastViewed2)) -> \(result)")
                    return result
                }
                
                // Third priority: activity count (most active first)
                let count1 = userActivityCounts[user1.id] ?? 0
                let count2 = userActivityCounts[user2.id] ?? 0
                
                if count1 != count2 {
                    return count1 > count2
                }
                
                // Fourth priority already evaluated via rank; no additional avatar comparison needed here
                
                // Final priority: most recent activity
                let user1RecentActivity = recentActivity.filter { $0.userId.uuidString == user1.id }.max { $0.timestamp < $1.timestamp }
                let user2RecentActivity = recentActivity.filter { $0.userId.uuidString == user2.id }.max { $0.timestamp < $1.timestamp }
                
                let timestamp1 = user1RecentActivity?.timestamp ?? Date.distantPast
                let timestamp2 = user2RecentActivity?.timestamp ?? Date.distantPast
                
                return timestamp1 > timestamp2
            }
            
            // Inject Snare sample profile for onboarding if user follows no one else
            if let userId = authService.session?.user.id {
                let firstReviewDone = UserDefaults.standard.bool(forKey: "first_review_completed_\(userId.uuidString)")
                if !firstReviewDone {
                    let alreadyHasSample = allUsers.contains { $0.id == SampleContent.sampleUserId }
                    if !alreadyHasSample {
                        print("🎯 [HomeViewCache] Inserting Snare sample profile into carousel list")
                        sortedOtherUsers.append(SampleContent.sampleProfile)
                    }
                }
            }
            // CRITICAL: Always put current user first, then sorted other users
            var finalSortedUsers: [Profile] = []
            if let currentUser = currentUser {
                finalSortedUsers.append(currentUser)
                print("✅ [HomeViewCache] Current user added first: \(currentUser.display_name ?? currentUser.username ?? "Unknown")")
            } else {
                print("❌ [HomeViewCache] Current user not found in allUsers list!")
            }
            finalSortedUsers.append(contentsOf: sortedOtherUsers)
            
            // FINAL VERIFICATION: Ensure current user is absolutely first
            let verifiedUsers = await ensureCurrentUserFirst(finalSortedUsers)
            
            // Update cache with verified users
            await MainActor.run {
                self.cachedFollowingUsers = verifiedUsers
                self.lastFollowingUsersFetch = Date()
                
                // Notify that following users have been updated
                NotificationCenter.default.post(name: .followingUsersUpdated, object: nil)
            }
            
            // Cache the following users
            cacheService.save(object: verifiedUsers, for: key("homeview_following_users_cache"))
            
            // print("🎵 [HomeViewCache] Final verification complete - \(verifiedUsers.count) users")
            // print("🎵 [HomeViewCache] Current user is first: \(verifiedUsers.first?.display_name ?? verifiedUsers.first?.username ?? "Unknown")")
            
            // Detailed order debugging
            // print("🎵 [HomeViewCache] Final order:")
            for (index, user) in verifiedUsers.enumerated() {
                let hasNewMusic = NewMusicIndicatorService.shared.hasNewMusic(for: user.id)
                let lastViewed = NewMusicIndicatorService.shared.getLastViewedTime(for: user.id)
                let indicator = hasNewMusic ? "🔵" : "⚪"
                let lastViewedText = lastViewed == Date.distantPast ? "never" : "\(Int(Date().timeIntervalSince(lastViewed)/60))m ago"
                // print("   \(index + 1). \(indicator) \(user.display_name ?? user.username ?? "Unknown") (last viewed: \(lastViewedText))")
            }
            
            let usersWithBlueCircles = verifiedUsers.filter { NewMusicIndicatorService.shared.hasNewMusic(for: $0.id) }
            // print("🎵 [HomeViewCache] Users with blue circles (\(usersWithBlueCircles.count)): \(usersWithBlueCircles.map { $0.display_name ?? $0.username ?? "Unknown" })")
            
            // Show users who haven't been viewed recently
            let neverViewedUsers = verifiedUsers.filter { NewMusicIndicatorService.shared.getLastViewedTime(for: $0.id) == Date.distantPast }
            // print("🎵 [HomeViewCache] Users never viewed (\(neverViewedUsers.count)): \(neverViewedUsers.map { $0.display_name ?? $0.username ?? "Unknown" })")
            
            return verifiedUsers
            
        } catch {
            print("❌ [HomeViewCache] Failed to load and sort following users: \(error)")
            return cachedFollowingUsers // Return cached data if available
        }
    }
    
    // MARK: - Cache Management
    
    private func key(_ base: String) -> String {
        if let uid = authService.session?.user.id.uuidString {
            return "\(base)_\(uid)"
        }
        return base
    }
    
    private func loadCachedData() {
        // Ensure we have a user id; otherwise skip initial cache load to avoid leaking previous user data
        guard let _ = authService.session?.user.id else {
            print("🚫 [HomeViewCache] Skipping cache load – no authenticated user yet")
            return
        }

        // Wipe legacy global caches once (for users upgrading without reinstall)
        cacheService.remove(for: "homeview_feed_cache")
        cacheService.remove(for: key("homeview_following_users_cache"))
        cacheService.remove(for: key("homeview_recently_played_cache"))
        // Load cached feed
        if let cachedFeed: [FeedItem] = cacheService.load(type: [FeedItem].self, for: key("homeview_feed_cache")) {
            cachedFollowingActivity = cachedFeed
            print("🚀 [HomeViewCache] Loaded cached feed (\(cachedFeed.count) items)")
        }
        
        // Load cached recently played
        if let cachedSongs: [Song] = cacheService.load(type: [Song].self, for: key("homeview_recently_played_cache")) {
            cachedRecentlyPlayed = cachedSongs
            print("🚀 [HomeViewCache] Loaded cached recently played (\(cachedSongs.count) songs)")
        }
        
        // Load cached following users and ensure current user is first
        if let cachedUsers: [Profile] = cacheService.load(type: [Profile].self, for: key("homeview_following_users_cache")) {
            // Ensure current user is first when loading from cache
            // Note: We can't use await here since this is called from init, so we'll do it in a Task
            cachedFollowingUsers = cachedUsers
            
            // Schedule a correction in the background
            Task {
                let correctedUsers = await self.ensureCurrentUserFirst(cachedUsers)
                
                // Update cache if order was corrected
                if correctedUsers != cachedUsers {
                    await MainActor.run {
                        self.cachedFollowingUsers = correctedUsers
                    }
                    self.cacheService.save(object: correctedUsers, for: key("homeview_following_users_cache"))
                    // print("🎵 [HomeViewCache] Corrected cached following users order - current user is now first")
                    // Notify that following users have been updated
                    NotificationCenter.default.post(name: .followingUsersUpdated, object: nil)
                }
            }
            
            print("🚀 [HomeViewCache] Loaded cached following users (\(cachedUsers.count) users)")
        }
    }
    
    // Helper function to ensure current user is always first
    // Lightweight resort that mirrors the main comparator but without network calls
    private func resortUsers(_ users: [Profile]) async -> [Profile] {
        guard users.count > 1 else { return users }
        let sorted = users.sorted { u1, u2 in
            if u1.id == authService.session?.user.id.uuidString { return true }
            if u2.id == authService.session?.user.id.uuidString { return false }
            let hasRing1 = NewMusicIndicatorService.shared.hasNewMusic(for: u1.id)
            let hasRing2 = NewMusicIndicatorService.shared.hasNewMusic(for: u2.id)
            if hasRing1 != hasRing2 { return hasRing1 }
            let hasAvatar1 = !(u1.avatar_url ?? "").isEmpty
            let hasAvatar2 = !(u2.avatar_url ?? "").isEmpty
            if hasAvatar1 != hasAvatar2 { return hasAvatar1 }
            let lv1 = NewMusicIndicatorService.shared.getLastViewedTime(for: u1.id)
            let lv2 = NewMusicIndicatorService.shared.getLastViewedTime(for: u2.id)
            return lv1 < lv2
        }
        return sorted
    }
    
    private func ensureCurrentUserFirst(_ users: [Profile]) async -> [Profile] {
        // Try to get current user ID with multiple fallbacks
        var currentUserId: String?
        
        // First try: direct auth service
        currentUserId = authService.session?.user.id.uuidString
        
        // Second try: try to get it from the profile service as a fallback
        if currentUserId == nil {
            print("⚠️ [HomeViewCache] Auth service not ready, trying profile service...")
            if let currentProfile = try? await profileService.fetchCurrentUserProfileAsync() {
                currentUserId = currentProfile.id
                print("✅ [HomeViewCache] Got current user ID from profile service: \(currentUserId ?? "nil")")
            }
        }
        
        // Third try: look for a profile that matches the current user's characteristics
        if currentUserId == nil {
            print("⚠️ [HomeViewCache] Still no current user ID, trying to identify by profile characteristics")
            // Look for a profile that might be the current user based on common patterns
            // This is a fallback for when auth service is completely unavailable
            for user in users {
                // Check if this user has characteristics that suggest they're the current user
                // (e.g., has a complete profile, recent activity, etc.)
                if user.display_name != nil && user.avatar_url != nil {
                    // This is a heuristic - assume the most complete profile might be the current user
                    currentUserId = user.id
                    print("🎯 [HomeViewCache] Identified potential current user by profile completeness: \(user.display_name ?? user.username ?? "Unknown")")
                    break
                }
            }
        }
        
        // If we still can't find the current user, return the list as-is but log the issue
        guard let currentUserId = currentUserId else {
            print("❌ [HomeViewCache] Could not identify current user - returning list unchanged")
            print("🎵 [HomeViewCache] Available users: \(users.map { $0.display_name ?? $0.username ?? "Unknown" })")
            return users
        }
        
        print("🎵 [HomeViewCache] Ensuring current user (\(currentUserId)) is first in list of \(users.count) users")
        
        // Check if current user is already first (case-insensitive comparison)
        if let firstUser = users.first, firstUser.id.lowercased() == currentUserId.lowercased() {
            print("✅ [HomeViewCache] Current user is already first: \(firstUser.display_name ?? firstUser.username ?? "Unknown")")
            return users
        }
        
        // Find current user and move to front (case-insensitive comparison)
        if let currentUserIndex = users.firstIndex(where: { $0.id.lowercased() == currentUserId.lowercased() }) {
            var reorderedUsers = users
            let currentUser = reorderedUsers.remove(at: currentUserIndex)
            reorderedUsers.insert(currentUser, at: 0)
            
            print("🔄 [HomeViewCache] Reordered list - current user (\(currentUser.display_name ?? currentUser.username ?? "Unknown")) is now first")
            print("🎵 [HomeViewCache] New order: \(reorderedUsers.map { $0.display_name ?? $0.username ?? "Unknown" })")
            return reorderedUsers
        }
        
        print("⚠️ [HomeViewCache] Current user not found in list, cannot reorder")
        print("🎵 [HomeViewCache] Available user IDs: \(users.map { $0.id })")
        print("🎵 [HomeViewCache] Looking for: \(currentUserId)")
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
    
    func invalidateFollowingUsersCache() {
        cachedFollowingUsers = []
        lastFollowingUsersFetch = nil
        cacheService.remove(for: key("homeview_following_users_cache"))
    }
    
    /// Force refresh the following users cache and ensure current user is first
    func forceRefreshFollowingUsers() async {
        print("🔄 [HomeViewCache] Force refreshing following users cache")
        await loadAndSortFollowingUsers(forceRefresh: true)
    }
    
    // MARK: - Helper Methods
    
    /// Check if there's any cached data available
    var hasAnyCachedData: Bool {
        return !cachedFollowingActivity.isEmpty || 
               !cachedRecentlyPlayed.isEmpty || 
               !cachedFollowingUsers.isEmpty
    }
    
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
        var sorted = feedItems.sorted { item1, item2 in
            let timestamp1 = getTimestamp(for: item1)
            let timestamp2 = getTimestamp(for: item2)
            return timestamp1 > timestamp2
        }
        
        // Handle Snare sample items
        if let userId = authService.session?.user.id {
            let firstReviewDone = UserDefaults.standard.bool(forKey: "first_review_completed_\(userId.uuidString)")
            let showFirstReviewPrompt = !firstReviewDone
            
            // Check if user has real followings (excluding sample profile)
            let realFollowings = userIdsToFetch.filter { $0 != SampleContent.sampleUserId && $0 != userId.uuidString }
            let hasRealFollowings = !realFollowings.isEmpty
            
            print("🎯 [HomeViewCache] Sample data check:")
            print("  - userId: \(userId)")
            print("  - firstReviewDone: \(firstReviewDone)")
            print("  - showFirstReviewPrompt: \(showFirstReviewPrompt)")
            print("  - userIdsToFetch: \(userIdsToFetch)")
            print("  - SampleContent.sampleUserId: \(SampleContent.sampleUserId)")
            print("  - realFollowings: \(realFollowings)")
            print("  - hasRealFollowings: \(hasRealFollowings)")
            print("  - realFollowings.count: \(realFollowings.count)")
            print("  - sorted.count before: \(sorted.count)")
            print("  - SampleContent.items.count: \(SampleContent.items.count)")
            
            // Only show sample data if tutorial not completed AND user has no real followings
            if showFirstReviewPrompt && !hasRealFollowings {
                // Ensure sample items are present and not duplicated
                sorted.removeAll { $0.isSample }
                sorted.insert(contentsOf: SampleContent.items, at: 0)
                print("🎯 [HomeViewCache] ✅ Added sample content for new user (\(SampleContent.items.count) items)")
                print("  - sorted.count after: \(sorted.count)")
                print("  - first item: \(sorted.first?.id ?? "none")")
            } else {
                // Remove sample items if tutorial completed OR user has real followings
                let beforeCount = sorted.count
                sorted.removeAll { $0.isSample }
                let afterCount = sorted.count
                let reason = hasRealFollowings ? "user has real followings" : "tutorial completed"
                print("🎯 [HomeViewCache] ❌ Removed sample content (\(reason))")
                print("  - Removed \(beforeCount - afterCount) sample items")
                print("  - sorted.count after: \(afterCount)")
            }
        } else {
            print("🎯 [HomeViewCache] ❌ No userId found, cannot check sample data")
        }
        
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
        case .repost(let repost):
            return repost.createdAt
        }
    }
}

// MARK: - Timeout Helper
// Note: withTimeout function is now in AsyncUtils.swift 
