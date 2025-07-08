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
    
    // Computed properties from managers
    var isLoading: Bool { loadingStateManager.isLoading }
    var error: String? { loadingStateManager.error }
    var isSyncing: Bool { musicServiceManager.isSyncing }
    
    private let pageSize = 10
    private var currentPage = 0
    
    init() {
        self.currentUserID = authService.session?.user.id
        
        // Cancel any existing task and start new one
        loadDataTask?.cancel()
        loadDataTask = Task {
            await loadAllData()
        }
    }
    
    func loadAllData() async {
        // Use cached data when available unless a manual refresh invalidates it
        if let lastFetch = lastFetchTime,
           Date().timeIntervalSince(lastFetch) < cacheValidDuration,
           !recentlyPlayed.isEmpty {
            print("📱 [HomeViewModel] Using cached data")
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
            print("❌ [HomeViewModel] Failed to load recently played: \(error.localizedDescription)")
            await MainActor.run {
                self.recentlyPlayed = []
            }
            loadingStateManager.setError("Failed to load recently played")
        }
    }
    
    private func fetchFollowingActivity() async {
        print("📱 [Following Feed] Fetching following activity...")
        do {
            guard let currentUserId = authService.session?.user.id else {
                print("❌ [Following Feed] No authenticated user")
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
                print("⚠️ [HomeViewModel] Failed to fetch reviews: \(error). Continuing with shares only.")
            }
            
            print("📱 [HomeViewModel] Received \(allHistory.count) listening items and \(allReviews.count) reviews from the service.")

            // 3. Filter to only intentional shares (exclude routine listening)
            let intentionalHistory = allHistory.filter { $0.shareType != .routine }
            
            // 4. Filter to only reviews that have content (review text or rating)
            let meaningfulReviews = allReviews.filter { review in
                let hasReviewText = review.review != nil && !review.review!.isEmpty
                let hasRating = review.rating != nil && review.rating! > 0
                return hasReviewText || hasRating
            }
            
            print("📱 [HomeViewModel] Filtered to \(intentionalHistory.count) intentional shares and \(meaningfulReviews.count) meaningful reviews.")

            // 5. Create FeedItems for both types
            var processedFeed: [FeedItem] = []
            
            // Add intentional shares
            let shareFeedItems = intentionalHistory.map { FeedItem.listening($0) }
            
            // Add reviews (user profiles should be loaded via join)
            let reviewFeedItems = meaningfulReviews.compactMap { review -> FeedItem? in
                if let userProfile = review.user {
                    return FeedItem.review(review, userProfile)
                } else {
                    print("⚠️ [HomeViewModel] Review missing user profile: \(review.id)")
                    return nil
                }
            }
            
            // Combine and sort by timestamp
            processedFeed = (shareFeedItems + reviewFeedItems).sorted { $0.timestamp > $1.timestamp }

            print("📱 [HomeViewModel] Finished processing. Produced \(processedFeed.count) final feed items.")

            await MainActor.run {
                print("✅ [Following Feed] Processed \(processedFeed.count) feed items.")
                self.followingActivity = processedFeed
                // Log the itemType of every FeedItem in followingActivity
                for item in processedFeed {
                    switch item {
                    case .listening:
                        print("[Following Feed] FeedItem type: listening")
                    case .review(let review, _):
                        print("[Following Feed] FeedItem type: review, itemType: \(review.itemType)")
                    }
                }
                // Initialize paging
                self.displayedFollowingActivity = Array(processedFeed.prefix(self.pageSize))
                self.currentPage = 1
            }

        } catch {
            print("❌ [HomeViewModel] An error occurred in fetchFollowingActivity: \(error)")
            await MainActor.run {
                self.followingActivity = []
            }
        }
    }
    
    func checkAppleMusicAuthStatus() async {
        appleMusicAuthStatus = await AppleMusicService.shared.authService.getCurrentAuthStatus()
    }
    
    func refreshAll() async {
        // Clear cache to force fresh data
        lastFetchTime = nil
        
        // Sync platforms first
        await musicServiceManager.syncAllPlatforms()
        
        // Then refresh content
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.fetchFollowingActivity() }
            group.addTask { await self.fetchRecentlyPlayed() }
        }
    }
    
    func refresh() async {
        // Cancel any existing refresh task
        refreshTask?.cancel()
        
        refreshTask = Task {
            // Clear cache to force fresh data on refresh
            lastFetchTime = nil
            await loadAllData()
        }
        
        await refreshTask?.value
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
}

fileprivate extension Array where Element == Song {
    func removingDuplicates() -> [Element] {
        var seen = Set<Element.ID>()
        return filter { seen.insert($0.id).inserted }
    }
} 
