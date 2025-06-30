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
    
    init() {
        self.currentUserID = authService.session?.user.id
        
        // Cancel any existing task and start new one
        loadDataTask?.cancel()
        loadDataTask = Task {
            await loadAllData()
        }
    }
    
    func loadAllData() async {
        self.isLoading = true
        self.error = nil
        
        async let recentlyPlayedTask = fetchRecentlyPlayed()
        async let followingActivityTask = fetchFollowingActivity()
        
        await recentlyPlayedTask
        await followingActivityTask
        
        self.isLoading = false
    }
    
    private func fetchRecentlyPlayed() async {
        // First, sync Apple Music history to get the latest plays
        if appleMusicAuthStatus == .authorized {
            await listeningHistoryService.syncAppleMusicHistory()
        }

        
        // First, sync Apple Music history to get the latest plays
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
            for user in followingUsers {
                print("   - \(user.username ?? "Unknown") (ID: \(user.id))")
            }
            
            print("📱 [Following Feed] Step 2: Fetching their recent activity...")
            
            var allFeedItems: [FeedItem] = []
            let followingUserIds = followingUsers.compactMap { UUID(uuidString: $0.id) }
            
            // Fetch most recent song for each user (limit 1)
            for user in followingUsers {
                do {
                    guard let userUUID = UUID(uuidString: user.id) else {
                        print("   ⚠️ Invalid UUID for user: \(user.username ?? "Unknown")")
                        continue
                    }
                    
                    let userHistory = try await supabaseService.fetchListeningHistory(userId: userUUID, limit: 1)
                    
                    if let mostRecentSong = userHistory.first {
                        allFeedItems.append(.listening(mostRecentSong))
                        if let song = mostRecentSong.song {
                            print("   🎵 \(user.username ?? "Unknown"): \(song.title) by \(song.artist)")
                        }
                    } else {
                        print("   🎵 \(user.username ?? "Unknown"): No recent songs")
                    }
                    
                } catch {
                    print("   ❌ Failed to fetch listening history for \(user.username ?? "Unknown"): \(error)")
                }
            }
            
            // Fetch recent reviews from all followed users
            do {
                let recentReviews = try await supabaseService.fetchRecentReviewsFromUsers(followingUserIds)
                
                // Filter out reviews without meaningful content
                let meaningfulReviews = recentReviews.filter { review in
                    if let reviewText = review.review, !reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return true
                    }
                    return false
                }
                
                print("   📝 Found \(meaningfulReviews.count) meaningful reviews (filtered from \(recentReviews.count) total)")
                
                for review in meaningfulReviews {
                    // Find the profile for this review
                    if let userProfile = followingUsers.first(where: { $0.id == review.userId }) {
                        allFeedItems.append(.review(review, userProfile))
                        print("   ⭐ \(userProfile.username ?? "Unknown"): reviewed \(review.itemType) - \(review.review?.prefix(30) ?? "")...")
                    }
                }
                
            } catch {
                print("   ❌ Failed to fetch reviews: \(error)")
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
