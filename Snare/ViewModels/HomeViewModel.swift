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
        print("📱 [Following Feed] Step 1: Fetching users you follow...")
        
        do {
            guard let currentUser = authService.session?.user else {
                print("❌ [Following Feed] No authenticated user")
                await MainActor.run {
                    self.followingActivity = []
                }
                return
            }
            
            let followingUsers = try await RelationshipService.shared.fetchFollowing(for: currentUser.id)
            
            print("✅ [Following Feed] Found \(followingUsers.count) users you follow")
            
            guard !followingUsers.isEmpty else {
                await MainActor.run {
                    self.followingActivity = []
                }
                return
            }
            
            print("📱 [Following Feed] Step 2: Fetching their recent activity...")
            
            let followingUserIds = followingUsers.compactMap { UUID(uuidString: $0.id) }
            
            // PERFORMANCE FIX: Use parallel task groups instead of sequential loops
            let allFeedItems = await withTaskGroup(of: [FeedItem].self) { group in
                var feedItems: [FeedItem] = []
                
                // Add task for fetching listening history for all users in parallel
                group.addTask {
                    do {
                        // PERFORMANCE OPTIMIZATION: Use bulk fetch instead of individual queries
                        let bulkHistory = try await self.supabaseService.fetchBulkMostRecentListeningHistory(userIds: followingUserIds)
                        
                        // Group by user and get most recent for each
                        var userToMostRecent: [String: ListeningHistory] = [:]
                        for history in bulkHistory {
                            let userId = history.userId.uuidString
                            if let existing = userToMostRecent[userId] {
                                if history.timestamp > existing.timestamp {
                                    userToMostRecent[userId] = history
                                }
                            } else {
                                userToMostRecent[userId] = history
                            }
                        }
                        
                        // Convert to feed items and log
                        var listeningItems: [FeedItem] = []
                        for (userId, mostRecentHistory) in userToMostRecent {
                            if let user = followingUsers.first(where: { $0.id == userId }) {
                                if let song = mostRecentHistory.song {
                                    print("   🎵 \(user.username ?? "Unknown"): \(song.title) by \(song.artist)")
                                }
                                listeningItems.append(.listening(mostRecentHistory))
                            }
                        }
                        
                        // Log users with no recent songs
                        for user in followingUsers {
                            if userToMostRecent[user.id] == nil {
                                print("   🎵 \(user.username ?? "Unknown"): No recent songs")
                            }
                        }
                        
                        return listeningItems
                        
                    } catch {
                        print("   ❌ Failed to fetch bulk listening history: \(error)")
                        return []
                    }
                }
                
                // Add task for fetching reviews in parallel
                group.addTask {
                    do {
                        let recentReviews = try await self.supabaseService.fetchRecentReviewsFromUsers(followingUserIds)
                        
                        // Filter out reviews without meaningful content
                        let meaningfulReviews = recentReviews.filter { review in
                            if let reviewText = review.review, !reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                return true
                            }
                            return false
                        }
                        
                        print("   📝 Found \(meaningfulReviews.count) meaningful reviews (filtered from \(recentReviews.count) total)")
                        
                        return meaningfulReviews.compactMap { review in
                            if let userProfile = followingUsers.first(where: { $0.id == review.userId }) {
                                print("   ⭐ \(userProfile.username ?? "Unknown"): reviewed \(review.itemType) - \(review.review?.prefix(30) ?? "")...")
                                return .review(review, userProfile)
                            }
                            return nil
                        }
                        
                    } catch {
                        print("   ❌ Failed to fetch reviews: \(error)")
                        return []
                    }
                }
                
                // Collect all results
                for await taskResult in group {
                    feedItems.append(contentsOf: taskResult)
                }
                
                return feedItems
            }
            
            // Sort all activity by timestamp (most recent first)
            let sortedActivity = allFeedItems.sorted { $0.timestamp > $1.timestamp }
            
            await MainActor.run {
                print("📱 [Following Feed] Step 2 complete - showing \(sortedActivity.count) total items in feed")
                self.followingActivity = sortedActivity
            }
            
        } catch {
            print("❌ [Following Feed] Error: \(error)")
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
