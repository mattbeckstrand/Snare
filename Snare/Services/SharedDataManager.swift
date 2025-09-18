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
    private let popularCacheDuration: TimeInterval = 7200 // PERF OPTIMIZATION: Increased to 2 hours for better performance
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
        
        // Listen for notifications to invalidate cache when data changes
        setupNotificationObservers()
    }
    
    private func setupNotificationObservers() {
        // Listen for following relationship changes to invalidate following cache
        NotificationCenter.default.addObserver(forName: .friendsDataChanged, object: nil, queue: .main) { [weak self] _ in
            Task { await self?.invalidateFollowingCache() }
        }
        
        // Listen for following users updates to invalidate following cache
        NotificationCenter.default.addObserver(forName: .followingUsersUpdated, object: nil, queue: .main) { [weak self] _ in
            Task { await self?.invalidateFollowingCache() }
        }
        
        // Listen for review changes that might affect user activity
        NotificationCenter.default.addObserver(forName: .reviewCreated, object: nil, queue: .main) { [weak self] _ in
            Task { await self?.invalidateFollowingCache() }
        }
        
        NotificationCenter.default.addObserver(forName: .reviewDeleted, object: nil, queue: .main) { [weak self] _ in
            Task { await self?.invalidateFollowingCache() }
        }
        
        // Listen for repost changes that might affect user activity
        NotificationCenter.default.addObserver(forName: .repostCreated, object: nil, queue: .main) { [weak self] _ in
            Task { await self?.invalidateFollowingCache() }
        }
        
        NotificationCenter.default.addObserver(forName: .repostDeleted, object: nil, queue: .main) { [weak self] _ in
            Task { await self?.invalidateFollowingCache() }
        }
        // Listen for profile updates to refresh current user profile immediately
        NotificationCenter.default.addObserver(forName: .userProfileUpdated, object: nil, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            Task {
                self.invalidateProfileCache()
                await self.loadCurrentUserProfile()
            }
        }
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
            
        } catch {
            // Handle error silently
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
            
        } catch {
            // Handle error silently
        }
        
        isLoadingFollowing = false
    }
    
    // MARK: - Popular Users Management
    
    func getPopularUsers(forceRefresh: Bool = false) async -> [Profile] {
        // PERF OPTIMIZATION: Return cached if available and fresh (unless force refresh)
        if !forceRefresh && !popularUsers.isEmpty,
           let lastFetch = lastPopularFetch,
           Date().timeIntervalSince(lastFetch) < popularCacheDuration {
            return popularUsers
        }
        
        // PERF OPTIMIZATION: Try to load from cache first if no fresh data
        if !forceRefresh && popularUsers.isEmpty {
            if let cachedPopular: [Profile] = cacheService.load(type: [Profile].self, for: key("shared_popular_users")) {
                popularUsers = cachedPopular
                lastPopularFetch = Date()
                return popularUsers
            }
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
            
        } catch {
            // Handle error silently
        }
        
        isLoadingPopular = false
    }
    
    // MARK: - Suggested Users Management
    
    func getSuggestedUsers(forceRefresh: Bool = false) async -> [Profile] {
        // PERF OPTIMIZATION: Use separate timestamp for suggestions (unless force refresh)
        if !forceRefresh && !suggestedUsers.isEmpty,
           let lastFetch = lastSuggestedFetch,
           Date().timeIntervalSince(lastFetch) < popularCacheDuration {
            return suggestedUsers
        }
        
        // PERF OPTIMIZATION: Try to load from cache first if no fresh data
        if !forceRefresh && suggestedUsers.isEmpty {
            if let cachedSuggested: [Profile] = cacheService.load(type: [Profile].self, for: key("shared_suggested_users")) {
                suggestedUsers = cachedSuggested
                lastSuggestedFetch = Date()
                return suggestedUsers
            }
        }
        
        // Load fresh data
        await loadSuggestedUsers()
        return suggestedUsers
    }
    
    private func loadSuggestedUsers() async {
        guard !isLoadingPopular else { 
            return 
        }
        isLoadingPopular = true
        defer { isLoadingPopular = false }
        
        do {
            // NOTE: This fetches users for SUGGESTIONS (excludes users you already follow)
            let suggested = try await friendsService.fetchSuggestedUsers()
            suggestedUsers = suggested
            lastSuggestedFetch = Date() // CRITICAL FIX: Use separate timestamp
            
            // Cache the suggested users
            cacheService.save(object: suggested, for: key("shared_suggested_users"))
            
        } catch {
            // Handle error silently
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
            
        } catch {
            // Handle error silently
        }
        
        isLoadingFavorites = false
    }
    
    // MARK: - Cache Management
    
    private func loadCachedData() {
        // Load cached profile
        if let cachedProfile: Profile = cacheService.load(type: Profile.self, for: key("shared_current_user_profile")) {
            currentUserProfile = cachedProfile
        }
        
        // Load cached following users
        if let cachedFollowing: [Profile] = cacheService.load(type: [Profile].self, for: key("shared_following_users")) {
            followingUsers = cachedFollowing
        }
        
        // Load cached popular users
        if let cachedPopular: [Profile] = cacheService.load(type: [Profile].self, for: key("shared_popular_users")) {
            popularUsers = cachedPopular
        }
        
        // Load cached suggested users
        if let cachedSuggested: [Profile] = cacheService.load(type: [Profile].self, for: key("shared_suggested_users")) {
            suggestedUsers = cachedSuggested
        }
        
        // Load cached favorites
        if let cachedFavorites: [UserFavorite] = cacheService.load(type: [UserFavorite].self, for: key("shared_current_user_favorites")) {
            currentUserFavorites = cachedFavorites
        }
    }
    
    // MARK: - Cache Invalidation
    
    func invalidateProfileCache() {
        currentUserProfile = nil
        lastProfileFetch = nil
        cacheService.remove(for: key("shared_current_user_profile"))
        // Also clear legacy/local keys to keep everything consistent
        cacheService.remove(for: "profile_cache")
        if let uid = AuthService.shared.session?.user.id.uuidString {
            cacheService.remove(for: "current_user_profile_\(uid)")
        }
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
    }
} 