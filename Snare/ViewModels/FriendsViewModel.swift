import Foundation
import Combine

@MainActor
class FriendsViewModel: ObservableObject {
    static let shared = FriendsViewModel()
    
    private var observerToken: NSObjectProtocol?

    private init() {
        observerToken = NotificationCenter.default.addObserver(forName: .friendsDataChanged, object: nil, queue: .main) { [weak self] _ in
            self?.handleFriendsDataChanged()
        }

        // Load cached data immediately on init
        loadCachedData()
    }

    deinit {
        if let token = observerToken {
            NotificationCenter.default.removeObserver(token)
        }
    }
    
    // Published properties for UI binding
    @Published var recommendedPeople: [RecommendedPerson] = []
    @Published var followingPeople: [Profile] = []
    @Published var availableUsersCount: Int = 0
    @Published var totalUsersCount: Int = 0
    @Published var networkDensity: Double = 0.0
    
    // Legacy properties (deprecated but kept for compatibility)
    @Published var popularProfiles: [Profile] = []
    @Published var popularTastemakers: [Tastemaker] = []
    @Published var contactProfiles: [Profile] = []
    @Published var suggestedProfiles: [Profile] = []
    
    // Loading / state flags
    @Published var isLoading: Bool = false
    @Published var isLoadingFollowing: Bool = false
    @Published var errorMessage: String?
    
    // Cache timestamps
    private var lastRecommendedFetch: Date?
    private var lastFollowingFetch: Date?
    private var lastPopularFetch: Date?
    private var lastSuggestedFetch: Date?
    
    // Cache durations (matching app-wide strategy)
    private let recommendedCacheDuration: TimeInterval = 300 // 5 minutes
    private let followingCacheDuration: TimeInterval = 180 // 3 minutes
    private let popularCacheDuration: TimeInterval = 7200 // 2 hours
    private let suggestedCacheDuration: TimeInterval = 1800 // 30 minutes
    
    // Performance optimizations
    private var currentTask: Task<Void, Never>?
    private var currentFollowingTask: Task<Void, Never>?
    
    // Reference to service layer
    private let friendsService = FriendsService.shared
    private let cacheService = CacheService.shared
    
    // Helper to prefix cache keys with the current user id to avoid cross-account leakage
    private func key(_ base: String) -> String {
        if let uid = AuthService.shared.session?.user.id.uuidString {
            return "\(base)_\(uid)"
        }
        return base
    }
    
    // MARK: - Data Loading
    
    func loadInitialData() async {
        // PERF OPTIMIZATION: Load cached data immediately for instant UI
        await loadCachedData()
        
        // PERF OPTIMIZATION: Load fresh data in background without blocking UI
        Task.detached(priority: .userInitiated) {
            await self.refreshAll(forceRefresh: false)
        }
        
        // Load following people
        await loadFollowingPeople()
        
        // Ensure recommendations are up-to-date with current following status
        await refreshRecommendationsForCurrentFollowing()
    }
    
    func loadFollowingPeople() async {
        // PERF OPTIMIZATION: Load cached following data immediately
        await loadCachedFollowingData()
        
        // PERF OPTIMIZATION: Load fresh following data in background
        Task.detached(priority: .userInitiated) {
            await self.refreshFollowingPeople(forceRefresh: false)
        }
    }
    
    // MARK: - Recommended People Management
    
    func getRecommendedPeople(forceRefresh: Bool = false) async -> [RecommendedPerson] {
        // If force refresh is requested, load fresh data in background but return cached immediately
        if forceRefresh {
            Task.detached(priority: .userInitiated) {
                await self.loadRecommendedPeople()
            }
            return recommendedPeople
        }
        
        // Return cached if available and fresh
        if !recommendedPeople.isEmpty,
           let lastFetch = lastRecommendedFetch,
           Date().timeIntervalSince(lastFetch) < recommendedCacheDuration {
            return recommendedPeople
        }
        
        // Load fresh data in background
        Task.detached(priority: .userInitiated) {
            await self.loadRecommendedPeople()
        }
        
        // Return cached data immediately (even if stale) for instant UI
        return recommendedPeople
    }
    
    private func loadRecommendedPeople() async {
        guard !isLoading else { return }
        
        isLoading = true
        defer { isLoading = false }
        
        do {
            // PERF OPTIMIZATION: Use smart network-based recommendations with higher limit
            let people = try await friendsService.fetchPeopleToFollowSmart(limit: 50)
            
            // Also get the network statistics for better context
            let networkStats = try await friendsService.getNetworkStatistics()
            
            await MainActor.run {
                self.availableUsersCount = networkStats.availableCount
                self.totalUsersCount = networkStats.totalUsers
                self.networkDensity = networkStats.networkDensity
                
                if !people.isEmpty {
                    self.recommendedPeople = people
                    self.lastRecommendedFetch = Date()
                    self.errorMessage = nil
                } else if networkStats.availableCount == 0 {
                    // Only show empty state if there are truly no users available to follow
                    self.recommendedPeople = []
                    self.lastRecommendedFetch = Date()
                    self.errorMessage = nil
                } else {
                    // If we have available users but no recommendations, there might be an issue
                    self.errorMessage = "Unable to load recommendations at this time"
                }
            }
            
            // Cache the results if we have any
            if !people.isEmpty {
                await cacheRecommendedPeople(people)
            }
            
            // Cache the network statistics
            await cacheAvailableUsersCount(networkStats.availableCount)
            await cacheNetworkStatistics(networkStats)
            
        } catch {
            await MainActor.run {
                // PERF OPTIMIZATION: Don't clear existing data on error, just show error message
                self.errorMessage = "Failed to refresh recommendations: \(error.localizedDescription)"
                
                // If we have no existing data, at least try to load from cache
                if self.recommendedPeople.isEmpty {
                    Task {
                        await self.loadFallbackData()
                    }
                }
            }
        }
    }
    
    // MARK: - Following People Management
    
    func getFollowingPeople(forceRefresh: Bool = false) async -> [Profile] {
        // If force refresh is requested, load fresh data in background but return cached immediately
        if forceRefresh {
            Task.detached(priority: .userInitiated) {
                await self.refreshFollowingPeople(forceRefresh: true)
            }
            return followingPeople
        }
        
        // Return cached if available and fresh
        if !followingPeople.isEmpty,
           let lastFetch = lastFollowingFetch,
           Date().timeIntervalSince(lastFetch) < followingCacheDuration {
            return followingPeople
        }
        
        // Load fresh data in background
        Task.detached(priority: .userInitiated) {
            await self.refreshFollowingPeople(forceRefresh: false)
        }
        
        // Return cached data immediately (even if stale) for instant UI
        return followingPeople
    }
    
    private func refreshFollowingPeople(forceRefresh: Bool = false) async {
        guard !isLoadingFollowing else { return }
        
        isLoadingFollowing = true
        defer { isLoadingFollowing = false }
        
        do {
            guard let currentUserId = AuthService.shared.session?.user.id else { return }
            
            let following = try await RelationshipService.shared.fetchFollowing(for: currentUserId)
            
            await MainActor.run {
                self.followingPeople = following
                self.lastFollowingFetch = Date()
            }
            
            // Cache the following people
            await cacheFollowingPeople(following)
            
        } catch {
            // Handle error silently - preserve cached data
        }
    }
    
    // MARK: - Refresh Methods
    
    /// Refresh recommendations to exclude users that the current user is already following
    private func refreshRecommendationsForCurrentFollowing() async {
        // Get current following list
        let currentFollowing = await getFollowingPeople(forceRefresh: false)
        let followingIds = Set(currentFollowing.map { $0.id.lowercased() })
        
        // Filter out already followed users from recommendations
        let filteredRecommendations = recommendedPeople.filter { recommendedPerson in
            !followingIds.contains(recommendedPerson.profile.id.lowercased())
        }
        
        // Update recommendations if any were filtered out
        if filteredRecommendations.count != recommendedPeople.count {
            await MainActor.run {
                self.recommendedPeople = filteredRecommendations
            }
            
            // Update cache
            await cacheRecommendedPeople(filteredRecommendations)
        }
    }
    
    func refreshAll(forceRefresh: Bool = false) async {
        // Cancel any existing tasks
        currentTask?.cancel()
        currentFollowingTask?.cancel()
        
        currentTask = Task {
            await performRefresh(forceRefresh: forceRefresh)
        }
        
        currentFollowingTask = Task {
            await refreshFollowingPeople(forceRefresh: forceRefresh)
        }
        
        await (currentTask?.value, currentFollowingTask?.value)
    }
    
    private func performRefresh(forceRefresh: Bool = false) async {
        isLoading = true
        errorMessage = nil
        
        defer { isLoading = false }
        
        do {
            // Check for cancellation
            try Task.checkCancellation()
            
            // PERF OPTIMIZATION: Use smart network-based recommendations with higher limit
            let people = try await friendsService.fetchPeopleToFollowSmart(limit: 50)
            
            // Check for cancellation before updating UI
            try Task.checkCancellation()
            
            // Also get the network statistics for better context
            let networkStats = try await friendsService.getNetworkStatistics()
            
            await MainActor.run {
                self.availableUsersCount = networkStats.availableCount
                self.totalUsersCount = networkStats.totalUsers
                self.networkDensity = networkStats.networkDensity
                
                if !people.isEmpty {
                    self.recommendedPeople = people
                    self.lastRecommendedFetch = Date()
                } else if networkStats.availableCount == 0 {
                    // Only show empty state if there are truly no users available to follow
                    self.recommendedPeople = []
                    self.lastRecommendedFetch = Date()
                } else {
                    // If we have available users but no recommendations, there might be an issue
                    self.errorMessage = "Unable to load recommendations at this time"
                }
            }
            
            // Cache the results if we have any
            if !people.isEmpty {
                await cacheRecommendedPeople(people)
            }
            
            // Cache the network statistics
            await cacheAvailableUsersCount(networkStats.availableCount)
            await cacheNetworkStatistics(networkStats)
            
        } catch is CancellationError {
            // Task was cancelled, don't show error
            return
        } catch {
            // Ignore benign cancellation or networking cancelled errors
            let lowerDesc = error.localizedDescription.lowercased()
            if lowerDesc.contains("cancelled") || lowerDesc.contains("canceled") {
                return
            }
            
            await MainActor.run {
                // PERF OPTIMIZATION: Don't clear existing data on error, just show error message
                self.errorMessage = "Failed to refresh recommendations: \(error.localizedDescription)"
                
                // If we have no existing data, at least try to load from cache
                if self.recommendedPeople.isEmpty {
                    Task {
                        await self.loadFallbackData()
                    }
                }
            }
        }
    }
    
    // MARK: - Fallback Data Loading
    
    private func loadFallbackData() async {
        do {
            // Try the comprehensive recommendation system first
            let comprehensiveRecommendations = try await friendsService.fetchComprehensiveRecommendations(limit: 50)
            
            if !comprehensiveRecommendations.isEmpty {
                await MainActor.run {
                    self.recommendedPeople = comprehensiveRecommendations
                    self.lastRecommendedFetch = Date()
                    self.errorMessage = nil
                }
                
                // Cache the fallback data
                await cacheRecommendedPeople(comprehensiveRecommendations)
                
                // Also update available users count
                let networkStats = try await friendsService.getNetworkStatistics()
                await MainActor.run {
                    self.availableUsersCount = networkStats.availableCount
                    self.totalUsersCount = networkStats.totalUsers
                    self.networkDensity = networkStats.networkDensity
                }
                await cacheAvailableUsersCount(networkStats.availableCount)
                await cacheNetworkStatistics(networkStats)
                
                return
            }
            
            // If comprehensive recommendations fail, fall back to simple popular users
            let fallbackUsers = try await friendsService.fetchPopularUsersForSuggestions(limit: 10)
            
            if !fallbackUsers.isEmpty {
                let fallbackPeople = fallbackUsers.map { profile in
                    RecommendedPerson(
                        profile: profile,
                        context: .popularCurator,
                        contextDetails: profile.tastemaker == true ? "Tastemaker" : "Popular"
                    )
                }
                
                await MainActor.run {
                    self.recommendedPeople = fallbackPeople
                    self.lastRecommendedFetch = Date()
                    self.errorMessage = nil // Clear error if we successfully loaded fallback data
                }
                
                // Cache the fallback data
                await cacheRecommendedPeople(fallbackPeople)
            }
        } catch {
            print("[FriendsViewModel] Error in fallback recommendation fetch: \(error)")
        }
    }
    
    // MARK: - Cache Management
    
    private func loadCachedData() {
        // Load cached recommended people
        if let cached: [RecommendedPerson] = cacheService.load(type: [RecommendedPerson].self, for: key("friends_recommended_people")) {
            recommendedPeople = cached
        }
        
        // Load cached following people
        if let cached: [Profile] = cacheService.load(type: [Profile].self, for: key("friends_following_people")) {
            followingPeople = cached
        }
        
        // Load cached available users count
        if let cached: Int = cacheService.load(type: Int.self, for: key("friends_available_users_count")) {
            availableUsersCount = cached
        }
        
        // Load cached network statistics
        if let cached: NetworkStatistics = cacheService.load(type: NetworkStatistics.self, for: key("friends_network_statistics")) {
            totalUsersCount = cached.totalUsers
            networkDensity = cached.networkDensity
        }
        
        // Load cached popular profiles
        if let cached: [Profile] = cacheService.load(type: [Profile].self, for: key("friends_popular_profiles")) {
            popularProfiles = cached
        }
        
        // Load cached suggested profiles
        if let cached: [Profile] = cacheService.load(type: [Profile].self, for: key("friends_suggested_profiles")) {
            suggestedProfiles = cached
        }
    }
    
    private func loadCachedFollowingData() async {
        if let cached: [Profile] = cacheService.load(type: [Profile].self, for: key("friends_following_people")) {
            followingPeople = cached
        }
    }
    
    private func cacheRecommendedPeople(_ people: [RecommendedPerson]) async {
        cacheService.save(object: people, for: key("friends_recommended_people"))
    }
    
    private func cacheFollowingPeople(_ people: [Profile]) async {
        cacheService.save(object: people, for: key("friends_following_people"))
    }
    
    private func cacheAvailableUsersCount(_ count: Int) async {
        cacheService.save(object: count, for: key("friends_available_users_count"))
    }
    
    private func cacheNetworkStatistics(_ stats: NetworkStatistics) async {
        cacheService.save(object: stats, for: key("friends_network_statistics"))
    }
    
    private func cachePopularProfiles(_ profiles: [Profile]) async {
        cacheService.save(object: profiles, for: key("friends_popular_profiles"))
    }
    
    private func cacheSuggestedProfiles(_ profiles: [Profile]) async {
        cacheService.save(object: profiles, for: key("friends_suggested_profiles"))
    }
    
    // MARK: - Legacy Data Loading (Background)
    
    private func loadLegacyDataInBackground() async {
        guard let currentUserId = AuthService.shared.session?.user.id else { return }
        
        do {
            let currentUserIdString = currentUserId.uuidString.lowercased()
            
            // Load legacy data concurrently for better performance
            async let popular = SharedDataManager.shared.getPopularUsers(forceRefresh: false)
            async let suggested = SharedDataManager.shared.getSuggestedUsers(forceRefresh: false)
            async let contacts = friendsService.fetchContactsOnSnare()
            
            let (popularUsers, suggestedUsers, contactUsers) = try await (popular, suggested, contacts)
            
            // Filter out current user
            let filteredPopular = popularUsers.filter { $0.id.lowercased() != currentUserIdString }
            let filteredSuggested = suggestedUsers.filter { $0.id.lowercased() != currentUserIdString }
            let filteredContacts = contactUsers.filter { $0.id.lowercased() != currentUserIdString }
            
            await MainActor.run {
                self.popularProfiles = filteredPopular
                self.suggestedProfiles = filteredSuggested
                self.contactProfiles = filteredContacts
                self.lastPopularFetch = Date()
                self.lastSuggestedFetch = Date()
            }
            
            // Cache the legacy data
            await cachePopularProfiles(filteredPopular)
            await cacheSuggestedProfiles(filteredSuggested)
            
            // Build tastemakers with reduced complexity
            let tastemakers = await buildTastemakersOptimized(from: filteredPopular.prefix(3))
            
            await MainActor.run {
                self.popularTastemakers = tastemakers
            }
            
        } catch {
            // Handle error silently in background
        }
    }
    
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
    
    // MARK: - Notification Handling
    private func handleFriendsDataChanged() {
        Task {
            // Refresh following people and available users count
            // This prevents cards from disappearing when following someone
            await self.refreshFollowingPeople(forceRefresh: true)
            
            // Also refresh network statistics since they may have changed
            do {
                let networkStats = try await friendsService.getNetworkStatistics()
                await MainActor.run {
                    self.availableUsersCount = networkStats.availableCount
                    self.totalUsersCount = networkStats.totalUsers
                    self.networkDensity = networkStats.networkDensity
                }
                await cacheAvailableUsersCount(networkStats.availableCount)
                await cacheNetworkStatistics(networkStats)
            } catch {
                // Ignore errors for network statistics
            }
        }
    }
    
    // MARK: - Local Helpers
    
    /// Remove a profile from recommendations after the current user starts following them so the UI updates immediately.
    /// NOTE: This is now only called when explicitly needed (e.g., when refreshing the page), not automatically on follow.
    /// Cards stay visible after following so users can unfollow them immediately if needed.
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
            await cachePopularProfiles(popularProfiles)
            await cacheSuggestedProfiles(suggestedProfiles)
        }
        
        // PERF OPTIMIZATION: Refresh following people to include the newly followed person
        Task {
            await refreshFollowingPeople(forceRefresh: true)
        }
    }
    
    /// Remove a profile from the following list after the current user unfollows them
    func removeFollowingPerson(withId id: String) {
        // Remove from following people
        followingPeople.removeAll { $0.id == id }
        
        // PERF OPTIMIZATION: Update cache
        Task {
            await cacheFollowingPeople(followingPeople)
        }
    }
    
    /// Legacy method for backward compatibility
    func removeSuggestedProfile(withId id: String) {
        removeRecommendedPerson(withId: id)
    }
    
    // MARK: - Cache Invalidation
    
    /// Clear all cached data
    func clearCache() {
        recommendedPeople.removeAll()
        followingPeople.removeAll()
        availableUsersCount = 0
        totalUsersCount = 0
        networkDensity = 0.0
        popularProfiles.removeAll()
        popularTastemakers.removeAll()
        contactProfiles.removeAll()
        suggestedProfiles.removeAll()
        
        // Clear timestamps
        lastRecommendedFetch = nil
        lastFollowingFetch = nil
        lastPopularFetch = nil
        lastSuggestedFetch = nil
        
        // Clear cache files
        cacheService.remove(for: key("friends_recommended_people"))
        cacheService.remove(for: key("friends_following_people"))
        cacheService.remove(for: key("friends_available_users_count"))
        cacheService.remove(for: key("friends_network_statistics"))
        cacheService.remove(for: key("friends_popular_profiles"))
        cacheService.remove(for: key("friends_suggested_profiles"))
    }
    
    /// Invalidate specific cache types
    func invalidateRecommendedCache() {
        lastRecommendedFetch = nil
        cacheService.remove(for: key("friends_recommended_people"))
    }
    
    func invalidateFollowingCache() {
        lastFollowingFetch = nil
        cacheService.remove(for: key("friends_following_people"))
    }
    
    func invalidateAvailableUsersCountCache() {
        cacheService.remove(for: key("friends_available_users_count"))
    }
    
    func invalidateNetworkStatisticsCache() {
        cacheService.remove(for: key("friends_network_statistics"))
    }
    
    func invalidatePopularCache() {
        lastPopularFetch = nil
        cacheService.remove(for: key("friends_popular_profiles"))
    }
    
    func invalidateSuggestedCache() {
        lastSuggestedFetch = nil
        cacheService.remove(for: key("friends_suggested_profiles"))
    }
}
