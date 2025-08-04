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
            // PHASE 2 OPTIMIZATION: Use shared data manager for faster loading
            guard let currentUser = authService.session?.user else {
                self.error = "Not logged in"
                isLoading = false
                return
            }
            
            // Load following users and current profile from shared manager (much faster)
            async let loadedFollowing = SharedDataManager.shared.getFollowingUsers()
            async let currentProfile = SharedDataManager.shared.getCurrentUserProfile()
            
            let (followingUsers, profile) = try await (loadedFollowing, currentProfile)
            
            guard let currentProfile = profile else {
                self.error = "Could not load profile"
                isLoading = false
                return
            }
            
            // Combine all users (current user + following users)
            var allUsers = [currentProfile]
            allUsers.append(contentsOf: followingUsers)

            // Sort all users by activity and new music indicators
            let sortedUsers = await sortUsersByActivity(allUsers)
            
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
            
            // Sort users by priority: current user first, then new music indicators, then activity count
            let sortedUsers = users.sorted { user1, user2 in
                // First priority: current user always comes first
                            let isCurrentUser1 = user1.id.lowercased() == authService.session?.user.id.uuidString.lowercased()
            let isCurrentUser2 = user2.id.lowercased() == authService.session?.user.id.uuidString.lowercased()
                
                if isCurrentUser1 != isCurrentUser2 {
                    return isCurrentUser1 && !isCurrentUser2
                }
                
                // Second priority: users with new music indicators (blue circles)
                let hasNewMusic1 = NewMusicIndicatorService.shared.hasNewMusic(for: user1.id)
                let hasNewMusic2 = NewMusicIndicatorService.shared.hasNewMusic(for: user2.id)
                
                if hasNewMusic1 != hasNewMusic2 {
                    return hasNewMusic1 && !hasNewMusic2
                }
                
                // Third priority: activity count (most active first)
                let count1 = userActivityCounts[user1.id] ?? 0
                let count2 = userActivityCounts[user2.id] ?? 0
                
                if count1 != count2 {
                    return count1 > count2
                }
                
                // Fourth priority: users with profile pictures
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
            
            return sortedUsers
        } catch {
            print("❌ [FollowingMusicViewModel] Error sorting users by activity: \(error)")
            return users
        }
    }

    func selectUser(_ user: Profile) async {
        // Cancel any existing task to prevent race conditions
        currentTask?.cancel()
        
        currentTask = Task {
            isLoading = true
            do {
                // ULTRA-FAST: Use cached following users if available, load in background if needed
                if following.isEmpty {
                    print("🎵 [FollowingMusicViewModel] Following list is empty, loading it first")
                    await loadFollowing()
                }
                
                // Ensure the user is in the following list
                if !following.contains(where: { $0.id == user.id }) {
                    print("🎵 [FollowingMusicViewModel] User not in following list, adding them")
                    following.append(user)
                    // Re-sort the list to maintain proper order
                    following = await sortUsersByActivity(following)
                }
                
                guard let userId = UUID(uuidString: user.id) else {
                    self.error = "Invalid user ID"
                    isLoading = false
                    return
                }
                
                print("🎵 [FollowingMusicViewModel] Loading history for user: \(user.display_name ?? user.username ?? "Unknown")")
                
                // Check privacy settings - if show_listening_activity is false, don't show any history
                if let privacySettings = user.privacy_settings,
                   !(privacySettings.show_listening_activity ?? true) {
                    print("🎵 [FollowingMusicViewModel] Listening activity is disabled for user: \(user.display_name ?? user.username ?? "Unknown")")
                    selectedUser = user
                    userHistory = []
                    isLoading = false
                    return
                }
                
                let history = try await supabaseService.fetchListeningHistory(userId: userId, limit: 25)
                
                // Only update if task wasn't cancelled
                guard !Task.isCancelled else { return }
                
                print("🎵 [FollowingMusicViewModel] Loaded \(history.count) history entries for user: \(user.display_name ?? user.username ?? "Unknown")")
                
                // Atomic update - both user and history together
                selectedUser = user
                print("🎵 [FollowingMusicViewModel] Set selectedUser to: \(user.display_name ?? user.username ?? "Unknown") with \(history.count) history entries")
                userHistory = history

                isLoading = false
            } catch {
                guard !Task.isCancelled else { return }
                print("❌ [FollowingMusicViewModel] Error loading history: \(error)")
                self.error = error.localizedDescription
                isLoading = false
            }
        }
        
        await currentTask?.value
    }

    /// Load listening history for a user without modifying `selectedUser`.
    /// Useful for in-place updates (e.g., paging between users in `RecentPlaysStoryView`).
    func loadHistory(for user: Profile) async {
        // ULTRA-FAST: Don't show loading state for background loads to avoid UI blocking
        let shouldShowLoading = selectedUser?.id == user.id
        
        if shouldShowLoading {
            isLoading = true
        }
        
        do {
            guard let userId = UUID(uuidString: user.id) else {
                self.error = "Invalid user ID"
                if shouldShowLoading {
                    isLoading = false
                }
                return
            }
            
            print("🎵 [FollowingMusicViewModel] Loading history for user: \(user.display_name ?? user.username ?? "Unknown")")
            
            // Check privacy settings - if show_listening_activity is false, don't show any history
            if let privacySettings = user.privacy_settings,
               !(privacySettings.show_listening_activity ?? true) {
                print("🎵 [FollowingMusicViewModel] Listening activity is disabled for user: \(user.display_name ?? user.username ?? "Unknown")")
                userHistory = []
                if shouldShowLoading {
                    isLoading = false
                }
                return
            }
            
            userHistory = try await supabaseService.fetchListeningHistory(userId: userId, limit: 25)
            print("🎵 [FollowingMusicViewModel] Loaded \(userHistory.count) history entries for user: \(user.display_name ?? user.username ?? "Unknown")")
            
            if shouldShowLoading {
                isLoading = false
            }
        } catch {
            print("❌ [FollowingMusicViewModel] Error loading history: \(error)")
            self.error = error.localizedDescription
            if shouldShowLoading {
                isLoading = false
            }
        }
    }
    
    /// Quickly synchronize the selected user without loading history
    /// Useful for UI updates when the user is already loaded
    func syncSelectedUser(_ user: Profile) {
        if selectedUser?.id != user.id {
            selectedUser = user
            print("🎵 [FollowingMusicViewModel] Synced selectedUser to: \(user.display_name ?? user.username ?? "Unknown")")
            
            // ULTRA-FAST: Preload history for this user in background
            Task.detached {
                if let userId = UUID(uuidString: user.id) {
                    try? await self.supabaseService.fetchListeningHistory(userId: userId, limit: 25)
                }
            }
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
            
            // Check privacy settings - if show_listening_activity is false, don't show any history
            if let privacySettings = user.privacy_settings,
               !(privacySettings.show_listening_activity ?? true) {
                print("🎵 [FollowingMusicViewModel] Listening activity is disabled for user: \(user.display_name ?? user.username ?? "Unknown")")
                userHistory = []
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

/// A dedicated view model for individual profile listening history sheets.
/// This provides complete data isolation - each profile gets its own instance.
@MainActor
class ProfileListeningHistoryViewModel: ObservableObject {
    @Published var profile: Profile
    @Published var listeningHistory: [ListeningHistory] = []
    @Published var isLoading = false
    @Published var error: String?
    
    private let supabaseService = SupabaseService.shared
    private var currentTask: Task<Void, Never>?
    private let mode: ListeningHistoryEditMode
    
    init(profile: Profile, mode: ListeningHistoryEditMode = .limited) {
        self.profile = profile
        self.mode = mode
        // ULTRA-FAST: Load history immediately when initialized
        Task {
            await loadHistory()
        }
    }
    
    deinit {
        currentTask?.cancel()
    }
    
    /// Load listening history for this specific profile
    func loadHistory() async {
        print("🐛 [ProfileListeningHistoryViewModel] loadHistory() called for: \(profile.display_name ?? profile.username ?? "Unknown")")
        currentTask?.cancel()
        
        currentTask = Task {
            print("🐛 [ProfileListeningHistoryViewModel] Setting isLoading = true")
            isLoading = true
            error = nil
            
            do {
                guard let userId = UUID(uuidString: profile.id) else {
                    print("🐛 [ProfileListeningHistoryViewModel] ERROR: Invalid user ID: \(profile.id)")
                    self.error = "Invalid user ID"
                    isLoading = false
                    return
                }
                
                print("🎵 [ProfileListeningHistoryViewModel] Loading history for: \(profile.display_name ?? profile.username ?? "Unknown")")
                print("🐛 [ProfileListeningHistoryViewModel] Mode: \(mode)")
                
                // Check privacy settings - if show_listening_activity is false, don't show any history
                if let privacySettings = profile.privacy_settings,
                   !(privacySettings.show_listening_activity ?? true) {
                    print("🎵 [ProfileListeningHistoryViewModel] Listening activity is disabled for user: \(profile.display_name ?? profile.username ?? "Unknown")")
                    listeningHistory = []
                    isLoading = false
                    return
                }
                
                let limit = mode == .full ? 500 : 25  // Load many more songs in full mode
                print("🐛 [ProfileListeningHistoryViewModel] About to call supabaseService.fetchListeningHistory with userId: \(userId), limit: \(limit)")
                
                let history = try await supabaseService.fetchListeningHistory(userId: userId, limit: limit)
                
                // Only update if task wasn't cancelled
                guard !Task.isCancelled else { 
                    print("🐛 [ProfileListeningHistoryViewModel] Task was cancelled, returning")
                    return 
                }
                
                print("🎵 [ProfileListeningHistoryViewModel] Loaded \(history.count) entries for: \(profile.display_name ?? profile.username ?? "Unknown")")
                print("🐛 [ProfileListeningHistoryViewModel] Setting listeningHistory and isLoading = false")
                listeningHistory = history
                isLoading = false
            } catch {
                guard !Task.isCancelled else { 
                    print("🐛 [ProfileListeningHistoryViewModel] Task was cancelled in catch block, returning")
                    return 
                }
                print("❌ [ProfileListeningHistoryViewModel] Error loading history: \(error)")
                print("🐛 [ProfileListeningHistoryViewModel] Error type: \(type(of: error))")
                print("🐛 [ProfileListeningHistoryViewModel] Setting error and isLoading = false")
                self.error = error.localizedDescription
                isLoading = false
            }
        }
        
        print("🐛 [ProfileListeningHistoryViewModel] Awaiting currentTask...")
        await currentTask?.value
        print("🐛 [ProfileListeningHistoryViewModel] currentTask completed")
    }
    
    /// Refresh the listening history
    func refresh() async {
        await loadHistory()
    }
} 

