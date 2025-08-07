import Foundation
import Combine

class FriendsViewModel: ObservableObject {
    static let shared = FriendsViewModel()
    private init() {
        NotificationCenter.default.addObserver(self, selector: #selector(handleFriendsDataChanged), name: .friendsDataChanged, object: nil)
    }
    
    // Published properties for UI binding
    @Published var recommendedPeople: [RecommendedPerson] = []
    @Published var followingPeople: [Profile] = []
    
    // Legacy properties (deprecated but kept for compatibility)
    @Published var popularProfiles: [Profile] = []
    @Published var popularTastemakers: [Tastemaker] = []
    @Published var contactProfiles: [Profile] = []
    @Published var suggestedProfiles: [Profile] = []
    
    // Loading / state flags
    @Published var isLoading: Bool = false
    @Published var isLoadingFollowing: Bool = false
    @Published var errorMessage: String?
    
    // Performance optimizations
    private var lastRefreshTime: Date?
    private let refreshCooldown: TimeInterval = 300 // Increased to 5 minutes for better performance
    private var currentTask: Task<Void, Never>?
    
    // Reference to service layer
    private let friendsService = FriendsService.shared
    
    // MARK: - Data Loading
    @MainActor
    func loadInitialData() async {
        // Clear cache to ensure fresh data with proper filtering
        clearCache()
        
        // PERF OPTIMIZATION: Load cached data immediately for instant UI
        await loadCachedData()
        
        // Only refresh if we don't have data or if it's been a while
        let shouldLoad = recommendedPeople.isEmpty || 
                        (lastRefreshTime == nil || Date().timeIntervalSince(lastRefreshTime!) > refreshCooldown)
        
        if shouldLoad {
            // PERF OPTIMIZATION: Load data in background without blocking UI
            Task {
                await refreshAll()
            }
        }
        
        // Load following people
        await loadFollowingPeople()
    }
    
    @MainActor
    func loadFollowingPeople() async {
        // PERF OPTIMIZATION: Load cached following data immediately
        await loadCachedFollowingData()
        
        // Load fresh following data in background
        Task {
            await refreshFollowingPeople()
        }
    }
    
    @MainActor
    private func refreshFollowingPeople() async {
        guard !isLoadingFollowing else { return }
        
        isLoadingFollowing = true
        defer { isLoadingFollowing = false }
        
        do {
            guard let currentUserId = AuthService.shared.session?.user.id else { return }
            
            let following = try await RelationshipService.shared.fetchFollowing(for: currentUserId)
            followingPeople = following
            
            // Cache the following people
            await cacheFollowingPeople(following)
            
        } catch {
            // Handle error silently
        }
    }
    
    @MainActor
    func refreshAll() async {
        // Cancel any existing task
        currentTask?.cancel()
        
        // Check if we're already loading
        if isLoading { return }
        
        // Check cooldown to prevent excessive refreshes
        if let lastRefresh = lastRefreshTime,
           Date().timeIntervalSince(lastRefresh) < refreshCooldown {
            return
        }
        
        currentTask = Task {
            await performRefresh()
        }
        
        await currentTask?.value
        
        // Also refresh following people
        await refreshFollowingPeople()
    }
    
    @MainActor
    private func performRefresh() async {
        isLoading = true
        errorMessage = nil
        
        defer { 
            isLoading = false
            lastRefreshTime = Date()
        }
        
        do {
            // Check for cancellation
            try Task.checkCancellation()
            
            // PERF OPTIMIZATION: Only invalidate caches if we have fresh data
            // Don't force invalidate on every refresh
            
            // PERF OPTIMIZATION: Use smart network-based recommendations
            let people = try await friendsService.fetchPeopleToFollowSmart(limit: 15)
            
            // Check for cancellation before updating UI
            try Task.checkCancellation()
            
            if !people.isEmpty {
                recommendedPeople = people
                // PERF OPTIMIZATION: Cache the results immediately
                await cacheRecommendedPeople(people)
                
                // Print some information about what we got
                                  // Got \(people.count) recommended people
                if let firstPerson = people.first {
                                          // First person: \(firstPerson.profile.display_name ?? firstPerson.profile.username ?? "Unknown")
                }
            } else {
                print("DEBUG: No recommended people returned")
            }
            
            // PERF OPTIMIZATION: Load legacy data only if needed and in background
            // Temporarily disabled to isolate the issue
            // Task.detached(priority: .utility) {
            //     await self.loadLegacyDataInBackground()
            // }
            
        } catch is CancellationError {
            // Task was cancelled, don't show error
            return
        } catch {
            // Ignore benign cancellation or networking cancelled errors
            let lowerDesc = error.localizedDescription.lowercased()
            if lowerDesc.contains("cancelled") || lowerDesc.contains("canceled") {
                return
            }
            
            // PERF OPTIMIZATION: Don't clear existing data on error, just show error message
            print("DEBUG ERROR: \(error)")
            print("DEBUG ERROR DESCRIPTION: \(error.localizedDescription)")
            errorMessage = "Failed to refresh recommendations: \(error.localizedDescription)"
            
            // If we have no existing data, at least try to load from cache
            if recommendedPeople.isEmpty {
                await loadFallbackData()
            }
        }
    }
    
    // PERF OPTIMIZATION: Load legacy data in background without blocking UI
    @MainActor
    private func loadLegacyDataInBackground() async {
        guard let currentUserId = AuthService.shared.session?.user.id else { return }
        
        do {
            let currentUserIdString = currentUserId.uuidString.lowercased()
            
            // Load legacy data concurrently for better performance
            async let popular = SharedDataManager.shared.getPopularUsers(forceRefresh: false) // Don't force refresh
            async let suggested = SharedDataManager.shared.getSuggestedUsers(forceRefresh: false) // Don't force refresh
            async let contacts = friendsService.fetchContactsOnSnare()
            
            let (popularUsers, suggestedUsers, contactUsers) = try await (popular, suggested, contacts)
            
            // Filter out current user
            popularProfiles = popularUsers.filter { $0.id.lowercased() != currentUserIdString }
            suggestedProfiles = suggestedUsers.filter { $0.id.lowercased() != currentUserIdString }
            contactProfiles = contactUsers.filter { $0.id.lowercased() != currentUserIdString }
            
            // PERF OPTIMIZATION: Build tastemakers with reduced complexity
            let tastemakers = await buildTastemakersOptimized(from: popularProfiles.prefix(3)) // Reduced from 5 to 3
            
            popularTastemakers = tastemakers
            
        } catch {
            // Handle error silently in background
        }
    }
    
    // PERF OPTIMIZATION: Build tastemakers with reduced complexity
    private func buildTastemakersOptimized(from profiles: ArraySlice<Profile>) async -> [Tastemaker] {
        return await withTaskGroup(of: Tastemaker.self, returning: [Tastemaker].self) { group in
            for profile in profiles {
                group.addTask {
                    // PERF OPTIMIZATION: Skip complex queries for better performance
                    return Tastemaker(profile: profile, lastListenedSong: nil, latestDiscovery: nil)
                }
            }
            
            var results: [Tastemaker] = []
            for await res in group {
                results.append(res)
            }
            return results.sorted { profile1, profile2 in
                if (profile1.profile.tastemaker ?? false) != (profile2.profile.tastemaker ?? false) {
                    return (profile1.profile.tastemaker ?? false) && !(profile2.profile.tastemaker ?? false)
                }
                return (profile1.profile.created_at ?? "") > (profile2.profile.created_at ?? "")
            }
        }
    }
    
    @MainActor
    private func loadFallbackData() async {
        do {
            // Use fetchPopularUsersForSuggestions which excludes users you already follow
            let fallbackUsers = try await friendsService.fetchPopularUsersForSuggestions(limit: 10)
            
            if !fallbackUsers.isEmpty {
                recommendedPeople = fallbackUsers.map { profile in
                    RecommendedPerson(
                        profile: profile,
                        context: .popularCurator,
                        contextDetails: profile.tastemaker == true ? "Tastemaker" : "Popular"
                    )
                }
                errorMessage = nil // Clear error if we successfully loaded fallback data
            }
        } catch {
            // If fallback also fails, keep the error message
        }
    }
    
    // PERF OPTIMIZATION: Load cached data immediately
    @MainActor
    private func loadCachedData() async {
        if let cached: [RecommendedPerson] = CacheService.shared.load(type: [RecommendedPerson].self, for: "friends_recommended_people") {
            recommendedPeople = cached
        }
    }
    
    // PERF OPTIMIZATION: Load cached following data immediately
    @MainActor
    private func loadCachedFollowingData() async {
        if let cached: [Profile] = CacheService.shared.load(type: [Profile].self, for: "friends_following_people") {
            followingPeople = cached
        }
    }
    
    // PERF OPTIMIZATION: Cache recommended people
    @MainActor
    private func cacheRecommendedPeople(_ people: [RecommendedPerson]) async {
        CacheService.shared.save(object: people, for: "friends_recommended_people")
    }
    
    // PERF OPTIMIZATION: Cache following people
    @MainActor
    private func cacheFollowingPeople(_ people: [Profile]) async {
        CacheService.shared.save(object: people, for: "friends_following_people")
    }
    
    // MARK: - Notification Handling
    @objc private func handleFriendsDataChanged() {
        Task {
            await self.refreshAll()
        }
    }
    
    // MARK: - Local Helpers
    /// Remove a profile from recommendations after the current user starts following them so the UI updates immediately.
    @MainActor
    func removeRecommendedPerson(withId id: String) {
        // Remove from unified recommendations
        recommendedPeople.removeAll { $0.profile.id == id }
        
        // Remove from legacy arrays for backward compatibility
        suggestedProfiles.removeAll { $0.id == id }
        popularProfiles.removeAll { $0.id == id }
        popularTastemakers.removeAll { $0.profile.id == id }
        
        // INSTAGRAM-GRADE FIX: Also remove from SharedDataManager cache
        SharedDataManager.shared.suggestedUsers.removeAll { $0.id == id }
        SharedDataManager.shared.popularUsers.removeAll { $0.id == id }
        
        // PERF OPTIMIZATION: Update cache
        Task {
            await cacheRecommendedPeople(recommendedPeople)
        }
        
        // PERF OPTIMIZATION: Refresh following people to include the newly followed person
        Task {
            await refreshFollowingPeople()
        }
    }
    
    /// Legacy method for backward compatibility
    @MainActor
    func removeSuggestedProfile(withId id: String) {
        removeRecommendedPerson(withId: id)
    }
    
    // MARK: - Performance Helpers
    
    /// Check if we should refresh data based on time elapsed
    private func shouldRefresh() -> Bool {
        guard let lastRefresh = lastRefreshTime else { return true }
        return Date().timeIntervalSince(lastRefresh) > refreshCooldown
    }
    
    /// Clear all cached data
    @MainActor
    func clearCache() {
        recommendedPeople.removeAll()
        followingPeople.removeAll()
        popularProfiles.removeAll()
        popularTastemakers.removeAll()
        contactProfiles.removeAll()
        suggestedProfiles.removeAll()
        lastRefreshTime = nil
        CacheService.shared.remove(for: "friends_recommended_people")
        CacheService.shared.remove(for: "friends_following_people")
    }
}
