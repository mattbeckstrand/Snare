import Foundation
import Combine

/// PHASE 2 OPTIMIZATION: Centralized data management to prevent redundant API calls
@MainActor
class SharedDataManager: ObservableObject {
    static let shared = SharedDataManager()
    
    // Shared data that multiple ViewModels need
    @Published var currentUserProfile: Profile?
    @Published var followingUsers: [Profile] = []
    @Published var popularUsers: [Profile] = []
    @Published var suggestedUsers: [Profile] = []
    @Published var currentUserFavorites: [UserFavorite] = []
    
    // Loading states
    @Published var isLoadingProfile = false
    @Published var isLoadingFollowing = false
    @Published var isLoadingPopular = false
    @Published var isLoadingFavorites = false
    
    // Cache timestamps
    private var lastProfileFetch: Date?
    private var lastFollowingFetch: Date?
    private var lastPopularFetch: Date?
    private var lastSuggestedFetch: Date? // CRITICAL FIX: Separate timestamp for suggestions
    private var lastFavoritesFetch: Date?
    
    // Cache durations (increased for better performance)
    private let profileCacheDuration: TimeInterval = 3600 // 1 hour
    private let followingCacheDuration: TimeInterval = 1800 // 30 minutes
    private let popularCacheDuration: TimeInterval = 3600 // 1 hour
    private let favoritesCacheDuration: TimeInterval = 900 // 15 minutes
    
    // Services
    private let profileService = ProfileService.shared
    private let relationshipService = RelationshipService.shared
    private let friendsService = FriendsService.shared
    private let cacheService = CacheService.shared
    
    // Helper to prefix cache keys with the current user id to avoid cross-account leakage on the same device
    private func key(_ base: String) -> String {
        if let uid = AuthService.shared.session?.user.id.uuidString {
            return "\(base)_\(uid)"
        }
        return base
    }
    
    private init() {
        // Load cached data on init
        loadCachedData()
    }
    
    // MARK: - Profile Management
    
    func getCurrentUserProfile() async -> Profile? {
        // Return cached if available and fresh
        if let profile = currentUserProfile,
           let lastFetch = lastProfileFetch,
           Date().timeIntervalSince(lastFetch) < profileCacheDuration {
            return profile
        }
        
        // Load fresh data
        await loadCurrentUserProfile()
        return currentUserProfile
    }
    
    private func loadCurrentUserProfile() async {
        guard !isLoadingProfile else { return }
        isLoadingProfile = true
        
        do {
            let profile = try await profileService.fetchCurrentUserProfileAsync()
            currentUserProfile = profile
            lastProfileFetch = Date()
            
            // Cache the profile
            cacheService.save(object: profile, for: key("shared_current_user_profile"))
            
            print("🚀 [SharedDataManager] Profile loaded and cached")
        } catch {
            print("❌ [SharedDataManager] Failed to load profile: \(error)")
        }
        
        isLoadingProfile = false
    }
    
    // MARK: - Following Users Management
    
    func getFollowingUsers() async -> [Profile] {
        // Return cached if available and fresh
        if !followingUsers.isEmpty,
           let lastFetch = lastFollowingFetch,
           Date().timeIntervalSince(lastFetch) < followingCacheDuration {
            return followingUsers
        }
        
        // Load fresh data
        await loadFollowingUsers()
        return followingUsers
    }
    
    private func loadFollowingUsers() async {
        guard !isLoadingFollowing else { return }
        isLoadingFollowing = true
        
        do {
            guard let currentUser = AuthService.shared.session?.user else {
                isLoadingFollowing = false
                return
            }
            
            let following = try await relationshipService.fetchFollowing(for: currentUser.id, currentUserId: currentUser.id)
            followingUsers = following
            lastFollowingFetch = Date()
            
            // Cache the following list
            cacheService.save(object: following, for: key("shared_following_users"))
            
            print("🚀 [SharedDataManager] Following users loaded and cached (\(following.count) users)")
        } catch {
            print("❌ [SharedDataManager] Failed to load following users: \(error)")
        }
        
        isLoadingFollowing = false
    }
    
    // MARK: - Popular Users Management
    
    func getPopularUsers(forceRefresh: Bool = false) async -> [Profile] {
        // Return cached if available and fresh (unless force refresh)
        if !forceRefresh && !popularUsers.isEmpty,
           let lastFetch = lastPopularFetch,
           Date().timeIntervalSince(lastFetch) < popularCacheDuration {
            return popularUsers
        }
        
        // Load fresh data
        await loadPopularUsers()
        return popularUsers
    }
    
    private func loadPopularUsers() async {
        guard !isLoadingPopular else { return }
        isLoadingPopular = true
        
        do {
            // NOTE: This fetches popular users for TASTEMAKERS (shows all, regardless of follow status)
            let popular = try await friendsService.fetchPopularUsers()
            popularUsers = popular
            lastPopularFetch = Date()
            
            // Cache the popular users
            cacheService.save(object: popular, for: key("shared_popular_users"))
            
            print("🚀 [SharedDataManager] Popular users loaded and cached (\(popular.count) users) - for tastemakers")
        } catch {
            print("❌ [SharedDataManager] Failed to load popular users: \(error)")
        }
        
        isLoadingPopular = false
    }
    
    // MARK: - Suggested Users Management
    
    func getSuggestedUsers(forceRefresh: Bool = false) async -> [Profile] {
        // CRITICAL FIX: Use separate timestamp for suggestions (unless force refresh)
        if !forceRefresh && !suggestedUsers.isEmpty,
           let lastFetch = lastSuggestedFetch,
           Date().timeIntervalSince(lastFetch) < popularCacheDuration {
            return suggestedUsers
        }
        
        // Load fresh data
        await loadSuggestedUsers()
        return suggestedUsers
    }
    
    private func loadSuggestedUsers() async {
        guard !isLoadingPopular else { 
            print("⏳ [SharedDataManager] Already loading suggested users, skipping...")
            return 
        }
        isLoadingPopular = true
        defer { isLoadingPopular = false }
        
        do {
            print("🔄 [SharedDataManager] Loading fresh suggested users...")
            // NOTE: This fetches users for SUGGESTIONS (excludes users you already follow)
            let suggested = try await friendsService.fetchSuggestedUsers()
            suggestedUsers = suggested
            lastSuggestedFetch = Date() // CRITICAL FIX: Use separate timestamp
            
            // Cache the suggested users
            cacheService.save(object: suggested, for: key("shared_suggested_users"))
            
            print("🚀 [SharedDataManager] Suggested users loaded and cached (\(suggested.count) users) - excludes followed users")
        } catch {
            print("❌ [SharedDataManager] Failed to load suggested users: \(error)")
        }
    }
    
    // MARK: - Favorites Management
    
    func getCurrentUserFavorites() async -> [UserFavorite] {
        // Return cached if available and fresh
        if !currentUserFavorites.isEmpty,
           let lastFetch = lastFavoritesFetch,
           Date().timeIntervalSince(lastFetch) < favoritesCacheDuration {
            return currentUserFavorites
        }
        
        // Load fresh data
        await loadCurrentUserFavorites()
        return currentUserFavorites
    }
    
    private func loadCurrentUserFavorites() async {
        guard !isLoadingFavorites else { return }
        isLoadingFavorites = true
        
        do {
            guard let currentUser = AuthService.shared.session?.user else {
                isLoadingFavorites = false
                return
            }
            
            let favorites = try await UnifiedReviewService.shared.fetchUserReviews(userId: currentUser.id.uuidString, currentUserId: currentUser.id)
            currentUserFavorites = favorites
            lastFavoritesFetch = Date()
            
            // Cache the favorites
            cacheService.save(object: favorites, for: key("shared_current_user_favorites"))
            
            print("🚀 [SharedDataManager] User favorites loaded and cached (\(favorites.count) favorites)")
        } catch {
            print("❌ [SharedDataManager] Failed to load user favorites: \(error)")
        }
        
        isLoadingFavorites = false
    }
    
    // MARK: - Cache Management
    
    private func loadCachedData() {
        // Load cached profile
        if let cachedProfile: Profile = cacheService.load(type: Profile.self, for: key("shared_current_user_profile")) {
            currentUserProfile = cachedProfile
            print("🚀 [SharedDataManager] Loaded cached profile")
        }
        
        // Load cached following users
        if let cachedFollowing: [Profile] = cacheService.load(type: [Profile].self, for: key("shared_following_users")) {
            followingUsers = cachedFollowing
            print("🚀 [SharedDataManager] Loaded cached following users (\(cachedFollowing.count) users)")
        }
        
        // Load cached popular users
        if let cachedPopular: [Profile] = cacheService.load(type: [Profile].self, for: key("shared_popular_users")) {
            popularUsers = cachedPopular
            print("🚀 [SharedDataManager] Loaded cached popular users (\(cachedPopular.count) users)")
        }
        
        // Load cached suggested users
        if let cachedSuggested: [Profile] = cacheService.load(type: [Profile].self, for: key("shared_suggested_users")) {
            suggestedUsers = cachedSuggested
            print("🚀 [SharedDataManager] Loaded cached suggested users (\(cachedSuggested.count) users)")
        }
        
        // Load cached favorites
        if let cachedFavorites: [UserFavorite] = cacheService.load(type: [UserFavorite].self, for: key("shared_current_user_favorites")) {
            currentUserFavorites = cachedFavorites
            print("🚀 [SharedDataManager] Loaded cached favorites (\(cachedFavorites.count) favorites)")
        }
    }
    
    // MARK: - Cache Invalidation
    
    func invalidateProfileCache() {
        currentUserProfile = nil
        lastProfileFetch = nil
        cacheService.remove(for: key("shared_current_user_profile"))
    }
    
    func invalidateFollowingCache() {
        followingUsers = []
        lastFollowingFetch = nil
        cacheService.remove(for: key("shared_following_users"))
    }
    
    func invalidatePopularCache() {
        popularUsers = []
        suggestedUsers = []
        lastPopularFetch = nil
        lastSuggestedFetch = nil // CRITICAL FIX: Also clear suggested timestamp
        cacheService.remove(for: key("shared_popular_users"))
        cacheService.remove(for: key("shared_suggested_users"))
    }
    
    func invalidateFavoritesCache() {
        currentUserFavorites = []
        lastFavoritesFetch = nil
        cacheService.remove(for: key("shared_current_user_favorites"))
    }
    
    func invalidateAllCaches() {
        invalidateProfileCache()
        invalidateFollowingCache()
        invalidatePopularCache()
        invalidateFavoritesCache()
    }
    
    // MARK: - Preloading
    
    func preloadAllData() async {
        print("🚀 [SharedDataManager] Starting preload of all shared data...")
        
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                await self.getCurrentUserProfile()
            }
            
            group.addTask {
                await self.getFollowingUsers()
            }
            
            group.addTask {
                await self.getPopularUsers()
            }
            
            group.addTask {
                await self.getSuggestedUsers()
            }
            
            group.addTask {
                await self.getCurrentUserFavorites()
            }
        }
        
        print("🚀 [SharedDataManager] All shared data preloaded!")
    }
} 