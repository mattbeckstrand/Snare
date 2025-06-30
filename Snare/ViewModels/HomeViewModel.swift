import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class HomeViewModel: ObservableObject, @unchecked Sendable {
    @Published var recentlyPlayed: [Song] = []
    @Published var followingActivity: [FeedItem] = []
    @Published var isLoading = false
    @Published var isRefreshing = false
    @Published var error: String?
    @Published var appleMusicAuthStatus: AppleMusicAuthStatus = .notDetermined
    @Published var isSyncing = false
    @Published var currentUserID: UUID?
    
    private let supabaseService = SupabaseService.shared
    private let appleMusicService = AppleMusicService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private let authService = AuthService.shared
    private var cancellables = Set<AnyCancellable>()
    
    // Task management to prevent duplicate execution
    private var loadDataTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    
    // Basic caching to prevent unnecessary API calls
    private var lastFetchTime: Date?
    private var cacheValidDuration: TimeInterval = 60 // 1 minute cache
    
    init() {
        self.currentUserID = authService.session?.user.id
        
        // Cancel any existing task and start new one
        loadDataTask?.cancel()
        loadDataTask = Task {
            await loadAllData()
        }
    }
    
    func loadAllData() async {
        // Check if we have recent data cached
        if let lastFetch = lastFetchTime,
           Date().timeIntervalSince(lastFetch) < cacheValidDuration,
           !recentlyPlayed.isEmpty {
            print("📱 [HomeViewModel] Using cached data")
            return
        }
        
        self.isLoading = true
        self.error = nil
        
        async let recentlyPlayedTask = fetchRecentlyPlayed()
        async let followingActivityTask = fetchFollowingActivity()
        
        await recentlyPlayedTask
        await followingActivityTask
        
        self.isLoading = false
        self.lastFetchTime = Date()
    }
    
    private func fetchRecentlyPlayed() async {
        // Only sync if we haven't synced recently
        if appleMusicAuthStatus == .authorized {
            await listeningHistoryService.syncAppleMusicHistory()
        }
        
        do {
            let songs = try await listeningHistoryService.getRecentHistory(limit: 20)
            await MainActor.run {
                self.recentlyPlayed = songs
            }
        } catch {
            await MainActor.run {
                self.error = "Failed to fetch recently played music. \(error.localizedDescription)"
            }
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
            let allHistory = try await listeningHistoryService.getRecentActivityForUsers(userIds: userIdsToFetch.compactMap(UUID.init))
            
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
            }

        } catch {
            print("❌ [HomeViewModel] An error occurred in fetchFollowingActivity: \(error)")
            await MainActor.run {
                self.followingActivity = []
            }
        }
    }
    
    func checkAppleMusicAuthStatus() async {
        appleMusicAuthStatus = await appleMusicService.authService.getCurrentAuthStatus()
    }
    
    func fetchRecentlyPlayedAppleMusic() async {
        isLoading = true
        error = nil
        do {
            let songs = try await appleMusicService.getRecentlyPlayed(limit: 20)
            await MainActor.run {
                self.recentlyPlayed = songs
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                self.error = "Failed to fetch recently played music from Apple Music. \(error.localizedDescription)"
                self.isLoading = false
            }
        }
    }

    func requestAppleMusicAuth() async {
        appleMusicAuthStatus = .authorizing
        let status = await appleMusicService.authService.requestAuthorization()
        if status == .authorized {
            appleMusicAuthStatus = .authorized
        } else {
            self.error = "Apple Music authorization was not granted."
            appleMusicAuthStatus = .notAuthorized
        }
    }
    
    func refreshAll() async {
        isSyncing = true
        // Clear cache to force fresh data
        lastFetchTime = nil
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.fetchFollowingActivity() }
            group.addTask { await self.fetchRecentlyPlayed() }
        }
        isSyncing = false
    }
    
    func refresh() async {
        // Cancel any existing refresh task
        refreshTask?.cancel()
        
        refreshTask = Task {
            await MainActor.run {
                self.isRefreshing = true
            }
            
            // Clear cache to force fresh data on refresh
            lastFetchTime = nil
            await loadAllData()
            
            await MainActor.run {
                self.isRefreshing = false
            }
        }
        
        await refreshTask?.value
    }
}

fileprivate extension Array where Element == Song {
    func removingDuplicates() -> [Element] {
        var seen = Set<Element.ID>()
        return filter { seen.insert($0.id).inserted }
    }
} 
