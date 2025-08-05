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
            // Only log first few users to reduce noise
            for (index, user) in sortedUsers.prefix(3).enumerated() {
                let hasNewMusic = NewMusicIndicatorService.shared.hasNewMusic(for: user.id)
            }
            #endif
            following = sortedUsers
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }
    
    /// Sort users using centralized sorting logic for consistency
    /// - Parameter users: Array of users to sort
    /// - Returns: Sorted array using consistent priority system
    private func sortUsersByActivity(_ users: [Profile]) async -> [Profile] {
        return HomeViewCacheManager.sortProfilesByPriority(users)
    }

    func selectUser(_ user: Profile) async {
        print("[FollowingMusicViewModel] selectUser called for \(user.username ?? "Unknown")")
        // Cancel any existing task to prevent race conditions
        currentTask?.cancel()
        
        currentTask = Task {
            print("[FollowingMusicViewModel] Starting Task for selectUser")
            isLoading = true
            do {
                // ULTRA-FAST: Use cached following users if available, load in background if needed
                if following.isEmpty {
                    print("[FollowingMusicViewModel] Following list is empty, loading...")
                    await loadFollowing()
                }
                
                // Ensure the user is in the following list
                if !following.contains(where: { $0.id == user.id }) {
                    print("[FollowingMusicViewModel] User not in following list, adding and re-sorting.")
                    following.append(user)
                    // Re-sort the list to maintain proper order
                    following = await sortUsersByActivity(following)
                }
                
                guard let userId = UUID(uuidString: user.id) else {
                    self.error = "Invalid user ID"
                    isLoading = false
                    print("[FollowingMusicViewModel] Invalid user ID: \(user.id)")
                    return
                }
                
                
                // Check privacy settings - if show_listening_activity is false, don't show any history
                if let privacySettings = user.privacy_settings,
                   !(privacySettings.show_listening_activity ?? true) {
                    print("[FollowingMusicViewModel] User has privacy enabled. Setting empty history.")
                    selectedUser = user
                    userHistory = []
                    isLoading = false
                    return
                }
                
                print("[FollowingMusicViewModel] Fetching listening history for user ID: \(userId)")
                let history = try await supabaseService.fetchListeningHistory(userId: userId, limit: 25)
                print("[FollowingMusicViewModel] Fetched \(history.count) items from history.")
                
                // Only update if task wasn't cancelled
                guard !Task.isCancelled else { 
                    print("[FollowingMusicViewModel] Task was cancelled before updating state.")
                    return 
                }
                
                
                // Atomic update - both user and history together
                print("[FollowingMusicViewModel] Setting selectedUser and userHistory.")
                selectedUser = user
                userHistory = history

                isLoading = false
                print("[FollowingMusicViewModel] selectUser completed successfully.")
            } catch {
                guard !Task.isCancelled else { 
                    print("[FollowingMusicViewModel] Task was cancelled due to error.")
                    return 
                }
                self.error = error.localizedDescription
                isLoading = false
                print("[FollowingMusicViewModel] selectUser failed with error: \(error.localizedDescription)")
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
            
            
            // Check privacy settings - if show_listening_activity is false, don't show any history
            if let privacySettings = user.privacy_settings,
               !(privacySettings.show_listening_activity ?? true) {
                userHistory = []
                if shouldShowLoading {
                    isLoading = false
                }
                return
            }
            
            userHistory = try await supabaseService.fetchListeningHistory(userId: userId, limit: 25)
            
            if shouldShowLoading {
                isLoading = false
            }
        } catch {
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
        currentTask?.cancel()
        
        currentTask = Task {
            isLoading = true
            error = nil
            
            do {
                guard let userId = UUID(uuidString: profile.id) else {
                    self.error = "Invalid user ID"
                    isLoading = false
                    return
                }
                
                
                // Check privacy settings - if show_listening_activity is false, don't show any history
                if let privacySettings = profile.privacy_settings,
                   !(privacySettings.show_listening_activity ?? true) {
                    listeningHistory = []
                    isLoading = false
                    return
                }
                
                let limit = mode == .full ? 500 : 25  // Load many more songs in full mode
                
                let history = try await supabaseService.fetchListeningHistory(userId: userId, limit: limit)
                
                // Only update if task wasn't cancelled
                guard !Task.isCancelled else { 
                    return 
                }
                
                listeningHistory = history
                isLoading = false
            } catch {
                guard !Task.isCancelled else { 
                    return 
                }
                self.error = error.localizedDescription
                isLoading = false
            }
        }
        
        await currentTask?.value
    }
    
    /// Refresh the listening history
    func refresh() async {
        await loadHistory()
    }
} 

