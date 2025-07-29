import Foundation
import Supabase

@MainActor
class FollowingMusicViewModel: ObservableObject {
    @Published var following: [Profile] = []
    @Published var selectedUser: Profile?
    @Published var userHistory: [ListeningHistory] = []
    @Published var isLoading = false
    @Published var error: String?

    private let relationshipService = RelationshipService.shared
    private let supabaseService = SupabaseService.shared
    private let authService = AuthService.shared
    private let profileService = ProfileService.shared
    
    private var currentTask: Task<Void, Never>?

    init() {
        // Observe profile updates to refresh following list so avatar changes propagate.
        NotificationCenter.default.addObserver(forName: .userProfileUpdated, object: nil, queue: .main) { [weak self] _ in
            Task { await self?.loadFollowing() }
        }
    }
    
    deinit {
        currentTask?.cancel()
    }

    func loadFollowing() async {
        isLoading = true
        do {
            guard let currentUser = authService.session?.user else {
                self.error = "Not logged in"
                isLoading = false
                return
            }
            var loadedFollowing = try await relationshipService.fetchFollowing(for: currentUser.id, currentUserId: currentUser.id)

            let currentProfile = try await profileService.fetchCurrentUserProfileAsync()
            print("currentProfile: \(currentProfile)")
            loadedFollowing.removeAll { $0.id == currentProfile.id }

            // Sort only the following users (not including current user)
            let sortedFollowing = await sortUsersByActivity(loadedFollowing)
            
            // Always put current user first, then the sorted following users
            var finalOrder: [Profile] = [currentProfile]
            finalOrder.append(contentsOf: sortedFollowing)
            
            let sortedUsers = finalOrder
            #if DEBUG
            print("🎵 [FollowingMusicViewModel] Sorted \(sortedUsers.count) users by activity")
            // Only log first few users to reduce noise
            for (index, user) in sortedUsers.prefix(3).enumerated() {
                let hasNewMusic = NewMusicIndicatorService.shared.hasNewMusic(for: user.id)
                print("🎵 [FollowingMusicViewModel] \(index + 1). \(user.display_name ?? user.username ?? "Unknown") - New music: \(hasNewMusic)")
            }
            #endif
            following = sortedUsers
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }
    
    /// Sort users by their recent listening activity
    /// - Parameter users: Array of users to sort
    /// - Returns: Sorted array with most active users first
    private func sortUsersByActivity(_ users: [Profile]) async -> [Profile] {
        do {
            // Get recent listening activity for all users
            let userIds = users.compactMap { UUID(uuidString: $0.id) }
            let recentActivity = try await ListeningHistoryService.shared.getRecentActivityForUsers(userIds: userIds)
            
            // Group activity by user and count recent plays (last 7 days)
            let sevenDaysAgo = Date().addingTimeInterval(-7 * 24 * 60 * 60)
            var userActivityCounts: [String: Int] = [:]
            
            for activity in recentActivity {
                if activity.timestamp > sevenDaysAgo {
                    let userId = activity.userId.uuidString
                    userActivityCounts[userId, default: 0] += 1
                }
            }
            
            // Sort users by priority: activity first, then new music indicators
            let sortedUsers = users.sorted { user1, user2 in
                // First priority: activity count (most active first)
                let count1 = userActivityCounts[user1.id] ?? 0
                let count2 = userActivityCounts[user2.id] ?? 0
                
                if count1 != count2 {
                    let result = count1 > count2
                    print("🎵 [Sorting] \(user1.display_name ?? user1.username ?? "Unknown") vs \(user2.display_name ?? user2.username ?? "Unknown"): Activity count - \(count1) vs \(count2) -> \(result)")
                    return result
                }
                
                // Second priority: users with new music indicators
                let hasNewMusic1 = NewMusicIndicatorService.shared.hasNewMusic(for: user1.id)
                let hasNewMusic2 = NewMusicIndicatorService.shared.hasNewMusic(for: user2.id)
                
                if hasNewMusic1 != hasNewMusic2 {
                    let result = hasNewMusic1 && !hasNewMusic2
                    // Removed excessive new music priority logging
                    return result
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
                
                let result = timestamp1 > timestamp2
                // Removed excessive sorting comparison logging
                return result
            }
            
            #if DEBUG
            // Only log final order in debug with limited entries
            print("🎵 [Sorting] Final order (first 5):")
            for (index, user) in sortedUsers.prefix(5).enumerated() {
                let hasNewMusic = NewMusicIndicatorService.shared.hasNewMusic(for: user.id)
                let activityCount = userActivityCounts[user.id] ?? 0
                print("🎵 [Sorting] \(index + 1). \(user.display_name ?? user.username ?? "Unknown") - New music: \(hasNewMusic), Activity: \(activityCount)")
            }
            #endif
            
            return sortedUsers
        } catch {
            print("Error sorting users by activity: \(error)")
            return users
        }
    }

    func selectUser(_ user: Profile) async {
        // Cancel any existing task to prevent race conditions
        currentTask?.cancel()
        
        currentTask = Task {
            isLoading = true
            do {
                guard let userId = UUID(uuidString: user.id) else {
                    self.error = "Invalid user ID"
                    isLoading = false
                    return
                }
                let history = try await supabaseService.fetchListeningHistory(userId: userId, limit: 25)
                
                // Only update if task wasn't cancelled
                guard !Task.isCancelled else { return }
                
                // Atomic update - both user and history together
                selectedUser = user
                userHistory = history
                isLoading = false
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
                isLoading = false
            }
        }
        
        await currentTask?.value
    }

    /// Load listening history for a user without modifying `selectedUser`.
    /// Useful for in-place updates (e.g., paging between users in `RecentPlaysStoryView`).
    func loadHistory(for user: Profile) async {
        isLoading = true
        do {
            guard let userId = UUID(uuidString: user.id) else {
                self.error = "Invalid user ID"
                isLoading = false
                return
            }
            userHistory = try await supabaseService.fetchListeningHistory(userId: userId, limit: 25)
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }
    
    /// Load the full listening history with pagination support for settings
    func loadFullHistory(for user: Profile, reset: Bool = true) async {
        if reset {
            isLoading = true
            userHistory = []
        }
        
        do {
            guard let userId = UUID(uuidString: user.id) else {
                self.error = "Invalid user ID"
                isLoading = false
                return
            }
            
            let offset = reset ? 0 : userHistory.count
            let newHistory = try await supabaseService.fetchListeningHistory(userId: userId, limit: 100, offset: offset)
            
            if reset {
                userHistory = newHistory
            } else {
                userHistory.append(contentsOf: newHistory)
            }
            
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }
} 

