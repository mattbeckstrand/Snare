import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class HomeViewModel: ObservableObject, @unchecked Sendable {
    @Published var recentlyPlayed: [Song] = []
    @Published var followingActivity: [FeedItem] = []
    @Published var appleMusicAuthStatus: AppleMusicAuthStatus = .notDetermined
    @Published var currentUserID: UUID?
    @Published var displayedFollowingActivity: [FeedItem] = []
    
    private let supabaseService = SupabaseService.shared
    private let musicServiceManager = MusicServiceManager.shared
    private let loadingStateManager = LoadingStateManager.shared
    private let authService = AuthService.shared
    private var cancellables = Set<AnyCancellable>()
    
    // Task management to prevent duplicate execution
    private var loadDataTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    
    // Basic caching to prevent unnecessary API calls
    private var lastFetchTime: Date?
    private var cacheValidDuration: TimeInterval = 60 // 1 minute cache
    
    // Add a flag to ensure data is loaded only once
    private var hasLoadedInitialData = false

    // Computed properties from managers
    var isLoading: Bool { loadingStateManager.isLoading }
    var error: String? { loadingStateManager.error }
    var isSyncing: Bool { musicServiceManager.isSyncing }
    
    private let pageSize = 10
    private var currentPage = 0
    
    init() {
        self.currentUserID = authService.session?.user.id

        // Observe review deletions to update feed immediately
        NotificationCenter.default.publisher(for: .reviewDeleted)
            .sink { [weak self] notif in
                guard let self = self, let deletedId = notif.object as? String else { return }
                Task { @MainActor in
                    self.followingActivity.removeAll { item in
                        if case .review(let fav, _) = item {
                            return fav.id == deletedId
                        }
                        return false
                    }
                    // Recompute displayed list
                    self.displayedFollowingActivity = Array(self.followingActivity.prefix(self.currentPage * self.pageSize))
                }
            }
            .store(in: &cancellables)
        
        // Observe discovery deletions to update feed immediately
        NotificationCenter.default.publisher(for: .discoveryDeleted)
            .sink { [weak self] notif in
                guard let self = self, let deletedId = notif.object as? String else { 
                    print("🐛 [HomeViewModel] Discovery deletion notification received but missing data")
                    return 
                }
                print("🐛 [HomeViewModel] Discovery deletion notification received for ID: \(deletedId)")
                print("🐛 [HomeViewModel] Current followingActivity count: \(self.followingActivity.count)")
                
                Task { @MainActor in
                    let beforeCount = self.followingActivity.count
                    self.followingActivity.removeAll { item in
                        if case .discovery(let discovery, _) = item {
                            let shouldRemove = discovery.id == deletedId
                            if shouldRemove {
                                print("🐛 [HomeViewModel] Removing discovery: \(discovery.id)")
                            }
                            return shouldRemove
                        }
                        return false
                    }
                    let afterCount = self.followingActivity.count
                    print("🐛 [HomeViewModel] Removed \(beforeCount - afterCount) items from feed")
                    
                    // Recompute displayed list
                    self.displayedFollowingActivity = Array(self.followingActivity.prefix(self.currentPage * self.pageSize))
                    print("🐛 [HomeViewModel] Updated displayedFollowingActivity count: \(self.displayedFollowingActivity.count)")
                }
            }
            .store(in: &cancellables)
        // Defer loading to a specific function call
    }
    
    func loadInitialData() async {
        guard !hasLoadedInitialData else { return }
        hasLoadedInitialData = true
        await loadAllData()
    }

    func loadAllData() async {
        // Use cached data when available unless a manual refresh invalidates it
        if let lastFetch = lastFetchTime,
           Date().timeIntervalSince(lastFetch) < cacheValidDuration,
           !recentlyPlayed.isEmpty {
            return
        }

        // Sync if needed, then fetch recently played
        if musicServiceManager.hasAnyConnection && musicServiceManager.needsSync {
            await musicServiceManager.quickSync()
        }
        
        await fetchRecentlyPlayed()

        // Following activity can be fetched in the background
        Task.detached { [weak self] in
            guard let self = self else { return }
            await self.fetchFollowingActivity()
        }

        self.lastFetchTime = Date()
    }
    
    private func fetchRecentlyPlayed() async {
        do {
            let songs = try await musicServiceManager.getRecentlyPlayed(limit: 20)
            await MainActor.run {
                self.recentlyPlayed = songs
            }
        } catch {
            await MainActor.run {
                self.recentlyPlayed = []
            }
            loadingStateManager.setError("Failed to load recently played")
        }
    }
    
    private func fetchFollowingActivity() async {
        do {
            guard let currentUserId = authService.session?.user.id else {
                self.followingActivity = []
                return
            }

            // 1. Get the list of users the current user is following.
            let followingUsers = try await RelationshipService.shared.fetchFollowing(for: currentUserId)
            var userIdsToFetch = followingUsers.map { $0.id }
            userIdsToFetch.append(currentUserId.uuidString) // Include current user's activity

            // 2. Fetch both listening activity and reviews for followed users
            let allHistory = try await ListeningHistoryService.shared.getRecentActivityForUsers(userIds: userIdsToFetch.compactMap(UUID.init))
            
            // Fetch reviews separately with error handling
            var allReviews: [UserFavorite] = []
            do {
                allReviews = try await supabaseService.fetchRecentReviewsFromUsers(userIdsToFetch.compactMap(UUID.init))
            } catch {
            }
            
            // Fetch discoveries for homepage feed
            var discoveries: [Discovery] = []
            do {
                discoveries = try await DiscoveryService.shared.fetchDiscoveries(limit: 100)
            } catch {
                // Silently handle discovery fetch errors
            }
            // 3. Filter to only intentional shares (exclude routine listening)
            let intentionalHistory = allHistory.filter { $0.shareType != .routine }
            
            // 4. Filter to only reviews that have content (review text or rating)
            let meaningfulReviews = allReviews.filter { review in
                let hasReviewText = review.review != nil && !review.review!.isEmpty
                let hasRating = review.rating != nil && review.rating! > 0
                return hasReviewText || hasRating
            }
            
            // 5. Filter discoveries to only include those from followed users
            let userIdsSet = Set(userIdsToFetch.map { $0.lowercased() })
            let followedDiscoveries = discoveries.filter { discovery in
                userIdsSet.contains(discovery.userId.lowercased())
            }
            // 6. Create FeedItems for all types
            var processedFeed: [FeedItem] = []
            
            // Add intentional shares
            let shareFeedItems = intentionalHistory.map { FeedItem.listening($0) }
            
            // Add reviews (user profiles should be loaded via join)
            let reviewFeedItems = meaningfulReviews.compactMap { review -> FeedItem? in
                if let userProfile = review.user {
                    return FeedItem.review(review, userProfile)
                } else {
                    return nil
                }
            }
            
            // Add discoveries
            let discoveryFeedItems = followedDiscoveries.compactMap { discovery -> FeedItem? in
                if let userProfile = discovery.user {
                    return FeedItem.discovery(discovery, userProfile)
                } else {
                    return nil
                }
            }
            // Combine and sort by timestamp
            processedFeed = (shareFeedItems + reviewFeedItems + discoveryFeedItems).sorted { $0.timestamp > $1.timestamp }

            await MainActor.run {
                self.followingActivity = processedFeed
                self.displayedFollowingActivity = Array(processedFeed.prefix(self.pageSize))
                self.currentPage = 1
            }

        } catch {
            await MainActor.run {
                self.followingActivity = []
            }
        }
    }
    
    func checkAppleMusicAuthStatus() async {
        appleMusicAuthStatus = await AppleMusicService.shared.authService.getCurrentAuthStatus()
    }
    
    func refresh(force: Bool = false) async {
        // Prevent multiple refreshes from running simultaneously
        guard refreshTask == nil else {
            // A refresh is already in progress, let it complete
            return await refreshTask?.value ?? ()
        }
        
        let task = Task {
            // If forced, clear the cache. Otherwise, respect the cache duration.
            if !force {
                if let lastFetch = lastFetchTime, Date().timeIntervalSince(lastFetch) < cacheValidDuration {
                    return // It's too soon to refresh
                }
            }
            lastFetchTime = nil // Invalidate cache for this refresh

            // Sync platforms first if needed
            if musicServiceManager.hasAnyConnection && musicServiceManager.needsSync {
                await musicServiceManager.syncAllPlatforms()
            }
            
            // Then refresh content
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await self.fetchFollowingActivity() }
                group.addTask { await self.fetchRecentlyPlayed() }
            }
            
            // Mark the refresh as complete
            refreshTask = nil
        }
        
        self.refreshTask = task
        await task.value
    }
    
    /// Loads the next page of following activity when the user scrolls near the end of the current list.
    func loadMoreFollowingActivityIfNeeded(currentItem item: FeedItem) {
        guard let lastItem = displayedFollowingActivity.last else { return }
        // Trigger only when the appearing item is the last currently displayed item
        guard item.id == lastItem.id else { return }
        // Stop if we've already loaded everything
        guard displayedFollowingActivity.count < followingActivity.count else { return }

        let nextIndexStart = displayedFollowingActivity.count
        let nextIndexEnd   = min(nextIndexStart + pageSize, followingActivity.count)
        let nextSlice      = followingActivity[nextIndexStart..<nextIndexEnd]
        displayedFollowingActivity.append(contentsOf: nextSlice)
        currentPage += 1
    }
    
    func fetchReview(byId reviewId: String) async -> UserFavorite? {
        return try? await SupabaseService.shared.client.database
            .from("reviews")
            .select(
                """
                *,
                user:profiles(*),
                song:songs(*)
                """
            )
            .eq("id", value: reviewId)
            .single()
            .execute()
            .value
    }
}

fileprivate extension Array where Element == Song {
    func removingDuplicates() -> [Element] {
        var seen = Set<Element.ID>()
        return filter { seen.insert($0.id).inserted }
    }
} 
