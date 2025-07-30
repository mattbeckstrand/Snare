import Foundation
import SwiftUI

/// ULTRA-FAST: Dedicated service for aggressive profile image preloading
@MainActor
class ProfileImagePreloader: ObservableObject {
    static let shared = ProfileImagePreloader()
    
    private let imageCacheService = ImageCacheService.shared
    private let cacheService = CacheService.shared
    private let profileService = ProfileService.shared
    
    // Track preloaded URLs to avoid duplicates
    private var preloadedUrls: Set<String> = []
    
    // Preloading queue for background processing
    private var preloadQueue: [String] = []
    private var isProcessingQueue = false
    
    private init() {
        // Start background processing
        startBackgroundProcessing()
    }
    
    // MARK: - Public Interface
    
    /// ULTRA-FAST: Preload profile image with highest priority
    func preloadProfileImage(urlString: String) {
        guard !urlString.isEmpty else { return }
        guard !preloadedUrls.contains(urlString) else { return }
        
        preloadedUrls.insert(urlString)
        imageCacheService.immediatePreloadProfileImage(urlString: urlString)
    }
    
    /// ULTRA-FAST: Batch preload profile images
    func batchPreloadProfileImages(urls: [String]) {
        let newUrls = urls.filter { !$0.isEmpty && !preloadedUrls.contains($0) && imageCacheService.getImageSync(from: $0) == nil }
        
        if !newUrls.isEmpty {
            // Add to preloaded set
            preloadedUrls.formUnion(newUrls)
            
            // Preload immediately with highest priority
            for url in newUrls {
                imageCacheService.immediatePreloadProfileImage(urlString: url)
            }
        }
    }
    
    /// ULTRA-FAST: Preload current user's profile image
    func preloadCurrentUserProfile() async {
        if let currentUser = AuthService.shared.session?.user {
            // Try cache first
            if let cachedProfile: Profile = cacheService.load(type: Profile.self, for: "current_user_profile") {
                if let avatarUrl = cachedProfile.avatar_url, !avatarUrl.isEmpty {
                    preloadProfileImage(urlString: avatarUrl)
                }
            }
            
            // Also fetch fresh and preload
            do {
                let profile = try await profileService.fetchCurrentUserProfileAsync()
                if let avatarUrl = profile.avatar_url, !avatarUrl.isEmpty {
                    preloadProfileImage(urlString: avatarUrl)
                }
            } catch {
                print("⚠️ [ProfileImagePreloader] Failed to fetch current user profile: \(error)")
            }
        }
    }
    
    /// ULTRA-FAST: Preload following users' profile images
    func preloadFollowingUsers() async {
        // Try cache first
        if let cachedFollowing: [Profile] = cacheService.load(type: [Profile].self, for: "shared_following_users") {
            let avatarUrls = cachedFollowing.compactMap { $0.avatar_url }.filter { !$0.isEmpty }
            batchPreloadProfileImages(urls: avatarUrls)
        }
        
        // Also fetch fresh and preload
        do {
            let followingVM = FollowingMusicViewModel()
            await followingVM.loadFollowing()
            
            let avatarUrls = followingVM.following.compactMap { $0.avatar_url }.filter { !$0.isEmpty }
            batchPreloadProfileImages(urls: avatarUrls)
        } catch {
            print("⚠️ [ProfileImagePreloader] Failed to fetch following users: \(error)")
        }
    }
    
    /// ULTRA-FAST: Preload popular users' profile images
    func preloadPopularUsers() async {
        // Try cache first
        if let cachedPopular: [Profile] = cacheService.load(type: [Profile].self, for: "shared_popular_users") {
            let avatarUrls = cachedPopular.compactMap { $0.avatar_url }.filter { !$0.isEmpty }
            batchPreloadProfileImages(urls: avatarUrls)
        }
    }
    
    /// ULTRA-FAST: Preload suggested users' profile images
    func preloadSuggestedUsers() async {
        // Try cache first
        if let cachedSuggested: [Profile] = cacheService.load(type: [Profile].self, for: "shared_suggested_users") {
            let avatarUrls = cachedSuggested.compactMap { $0.avatar_url }.filter { !$0.isEmpty }
            batchPreloadProfileImages(urls: avatarUrls)
        }
    }
    
    /// ULTRA-FAST: Preload all critical profile images
    func preloadAllCriticalProfileImages() async {
        print("🚀 [ProfileImagePreloader] Starting aggressive profile image preloading")
        
        // Preload in parallel for maximum speed
        async let currentUserTask = preloadCurrentUserProfile()
        async let followingTask = preloadFollowingUsers()
        async let popularTask = preloadPopularUsers()
        async let suggestedTask = preloadSuggestedUsers()
        
        // Wait for all to complete
        await (currentUserTask, followingTask, popularTask, suggestedTask)
        
        print("✅ [ProfileImagePreloader] Completed aggressive profile image preloading")
    }
    
    /// ULTRA-FAST: Preload profile images from feed items
    func preloadFeedProfileImages(feedItems: [FeedItem]) {
        let avatarUrls = feedItems.compactMap { item -> String? in
            switch item {
            case .listening(let history):
                return history.user?.avatar_url
            case .review(_, let profile):
                return profile.avatar_url
            case .discovery(_, let profile):
                return profile.avatar_url
            case .repost(let repost):
                return repost.user?.avatar_url
            }
        }.filter { !$0.isEmpty }
        
        batchPreloadProfileImages(urls: avatarUrls)
    }
    
    /// ULTRA-FAST: Preload upcoming profile images based on scroll position
    func preloadUpcomingProfileImages(allUrls: [String], currentIndex: Int, preloadCount: Int = 5) {
        let upcomingIndices = Array(currentIndex + 1..<min(currentIndex + 1 + preloadCount, allUrls.count))
        let upcomingUrls = upcomingIndices.compactMap { index in
            guard index < allUrls.count else { return nil }
            return allUrls[index]
        }.filter { !$0.isEmpty && !preloadedUrls.contains($0) && imageCacheService.getImageSync(from: $0) == nil }
        
        if !upcomingUrls.isEmpty {
            batchPreloadProfileImages(urls: upcomingUrls)
        }
    }
    
    // MARK: - Background Processing
    
    private func startBackgroundProcessing() {
        Task.detached(priority: .background) {
            while !Task.isCancelled {
                await self.processPreloadQueue()
                try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
            }
        }
    }
    
    private func processPreloadQueue() async {
        guard !isProcessingQueue else { return }
        isProcessingQueue = true
        
        while !preloadQueue.isEmpty && !Task.isCancelled {
            let url = preloadQueue.removeFirst()
            imageCacheService.preloadImage(urlString: url, priority: .utility)
        }
        
        isProcessingQueue = false
    }
    
    // MARK: - Cache Management
    
    /// Clear preloaded URLs tracking
    func clearPreloadedTracking() {
        preloadedUrls.removeAll()
    }
    
    /// Get preloading statistics
    func getPreloadingStats() -> (preloadedCount: Int, queueCount: Int) {
        return (preloadedUrls.count, preloadQueue.count)
    }
} 