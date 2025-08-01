import Foundation
import Combine

class FriendsViewModel: ObservableObject {
    static let shared = FriendsViewModel()
    private init() {
        NotificationCenter.default.addObserver(self, selector: #selector(handleFriendsDataChanged), name: .friendsDataChanged, object: nil)
    }
    
    // Published properties for UI binding
    @Published var recommendedPeople: [RecommendedPerson] = []
    
    // Legacy properties (deprecated but kept for compatibility)
    @Published var popularProfiles: [Profile] = []
    @Published var popularTastemakers: [Tastemaker] = []
    @Published var contactProfiles: [Profile] = []
    @Published var suggestedProfiles: [Profile] = []
    
    // Loading / state flags
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    
    // Reference to service layer
    private let friendsService = FriendsService.shared
    
    // MARK: - Data Loading
    @MainActor
    func loadInitialData() async {
        guard popularProfiles.isEmpty && contactProfiles.isEmpty && suggestedProfiles.isEmpty else { return }
        await refreshAll()
    }
    
    @MainActor
    func refreshAll() async {
        isLoading = true
        errorMessage = nil // Clear previous error
        defer { isLoading = false }
        
        do {
            // CRITICAL FIX: Force invalidate all caches on refresh to ensure fresh data
            print("🔄 [FRIENDS VIEW MODEL] Force invalidating caches for refresh")
            SharedDataManager.shared.invalidatePopularCache()
            SharedDataManager.shared.invalidateFollowingCache()
            
            // NEW: Unified People to Follow approach
            print("🎯 [FRIENDS VIEW MODEL] Loading unified people to follow")
            let people = try await friendsService.fetchPeopleToFollow(limit: 15)
            if !people.isEmpty {
                recommendedPeople = people
            }
            
            // LEGACY: Keep old approach for backward compatibility during transition
            guard let currentUserId = AuthService.shared.session?.user.id else {
                self.errorMessage = "Could not verify user. Please try again."
                self.popularTastemakers = []
                self.contactProfiles = []
                self.suggestedProfiles = []
                return
            }
            let currentUserIdString = currentUserId.uuidString.lowercased()
            
            // Load legacy data (for any remaining old UI components) - force refresh
            async let popular = SharedDataManager.shared.getPopularUsers(forceRefresh: true)
            async let suggested = SharedDataManager.shared.getSuggestedUsers(forceRefresh: true)
            async let contacts = friendsService.fetchContactsOnSnare()
            
            let (popularUsers, suggestedUsers, contactUsers) = try await (popular, suggested, contacts)
            
            // Filter out current user
            popularProfiles = popularUsers.filter { $0.id.lowercased() != currentUserIdString }
            suggestedProfiles = suggestedUsers.filter { $0.id.lowercased() != currentUserIdString }
            contactProfiles = contactUsers.filter { $0.id.lowercased() != currentUserIdString }
            
            // Build tastemaker-style objects (for legacy carousel if still needed)
            let tastemakers = await withTaskGroup(of: Tastemaker.self, returning: [Tastemaker].self) { group in
                for profile in popularProfiles.prefix(5) { // Limit to reduce load
                    group.addTask {
                        async let lastSong = ListeningHistoryService.shared.fetchLastListenedSong(for: profile.id)
                        async let latestDisc = DiscoveryService.shared.fetchLatestDiscovery(for: profile.id)
                        let (song, discovery) = await (lastSong, latestDisc)
                        return Tastemaker(profile: profile, lastListenedSong: song, latestDiscovery: discovery)
                    }
                }
                
                var results: [Tastemaker] = []
                for await res in group {
                    results.append(res)
                }
                return results.sorted { ($0.profile.followerCount ?? 0) > ($1.profile.followerCount ?? 0) }
            }
            
            popularTastemakers = tastemakers
            
            print("🎯 [FRIENDS VIEW MODEL] Loaded \(recommendedPeople.count) unified recommendations")
            
        } catch {
            // Ignore benign cancellation or networking cancelled errors
            if error is CancellationError {
                return
            }
            let lowerDesc = error.localizedDescription.lowercased()
            if lowerDesc.contains("cancelled") || lowerDesc.contains("canceled") {
                return
            }
            
            // CRITICAL FIX: Don't clear existing data on error, just show error message
            errorMessage = "Failed to refresh recommendations: \(error.localizedDescription)"
            print("❌ [FRIENDS VIEW MODEL] Error during refresh: \(error)")
            
            // If we have no existing data, at least try to load from cache
            if recommendedPeople.isEmpty {
                print("🔄 [FRIENDS VIEW MODEL] No existing data, attempting cache fallback")
                do {
                    // Try to load from cache without force refresh
                    async let popularFallback = SharedDataManager.shared.getPopularUsers(forceRefresh: false)
                    let fallbackUsers = try await popularFallback
                    
                    if !fallbackUsers.isEmpty {
                        recommendedPeople = fallbackUsers.prefix(10).map { profile in
                            RecommendedPerson(
                                profile: profile,
                                context: .popularCurator,
                                contextDetails: "\(profile.followerCount ?? 0) followers"
                            )
                        }
                        print("🔄 [FRIENDS VIEW MODEL] Loaded \(recommendedPeople.count) recommendations from cache fallback")
                        errorMessage = nil // Clear error if we successfully loaded fallback data
                    }
                } catch {
                    print("❌ [FRIENDS VIEW MODEL] Cache fallback also failed: \(error)")
                }
            }
        }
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
        
        print("🔧 [FRIENDS FIX] Removed user \(id) from all recommendations and cache")
    }
    
    /// Legacy method for backward compatibility
    @MainActor
    func removeSuggestedProfile(withId id: String) {
        removeRecommendedPerson(withId: id)
    }
}
