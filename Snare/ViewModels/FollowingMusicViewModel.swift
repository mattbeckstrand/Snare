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

    init() {
        // Observe profile updates to refresh following list so avatar changes propagate.
        NotificationCenter.default.addObserver(forName: .userProfileUpdated, object: nil, queue: .main) { [weak self] _ in
            Task { await self?.loadFollowing() }
        }
    }

    func loadFollowing() async {
        isLoading = true
        do {
            guard let currentUser = authService.session?.user else {
                self.error = "Not logged in"
                isLoading = false
                return
            }
            var loadedFollowing = try await relationshipService.fetchFollowing(for: currentUser.id)

            let currentProfile = try await profileService.fetchCurrentUserProfileAsync()
            loadedFollowing.removeAll { $0.id == currentProfile.id }
            loadedFollowing.insert(currentProfile, at: 0)

            // Sort users by recent activity (most active first)
            following = await sortUsersByActivity(loadedFollowing)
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
            
            // Sort users by priority: new music indicators first, then by activity
            return users.sorted { user1, user2 in
                // First priority: users with new music indicators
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
                } else {
                    // Third priority: most recent activity
                    let user1RecentActivity = recentActivity.filter { $0.userId.uuidString == user1.id }.max { $0.timestamp < $1.timestamp }
                    let user2RecentActivity = recentActivity.filter { $0.userId.uuidString == user2.id }.max { $0.timestamp < $1.timestamp }
                    
                    let timestamp1 = user1RecentActivity?.timestamp ?? Date.distantPast
                    let timestamp2 = user2RecentActivity?.timestamp ?? Date.distantPast
                    
                    return timestamp1 > timestamp2
                }
            }
        } catch {
            print("Error sorting users by activity: \(error)")
            return users
        }
    }

    func selectUser(_ user: Profile) async {
        selectedUser = user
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
} 
