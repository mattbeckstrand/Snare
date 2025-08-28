import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class HomeViewModel: ObservableObject, @unchecked Sendable {
    // MARK: - State
    @Published var recentlyPlayed: [Song] = []
    @Published var followingActivity: [FeedItem] = []
    @Published var appleMusicAuthStatus: AppleMusicAuthStatus = .notDetermined
    @Published var currentUserID: UUID?
    @Published var displayedFollowingActivity: [FeedItem] = []
    // FOR YOU feed
    @Published var forYouActivity: [FeedItem] = []
    @Published var displayedForYouActivity: [FeedItem] = []
    @Published var isForYouLoading = false
    @Published var forYouFeedError: String? = nil
    @Published var isHomeFeedLoading = false
    @Published var homeFeedError: String? = nil
    @Published var showFirstReviewPrompt: Bool = false
    
    enum TutorialPhase {
        case none
        case feedIntro
        case carouselIntro
        case plusIntro
        case songIntro
        case switchToForYouIntro
    }
    @Published var tutorialPhase: TutorialPhase = .none
    @Published var isPostingReview = false // NEW: Track when a review is being posted
    @Published var isPostingDiscovery = false // NEW: Track when a discovery is being posted
    @Published var pendingReviewId: String? = nil // NEW: Track pending review ID for loading state
    @Published var pendingDiscoveryId: String? = nil // NEW: Track pending discovery ID for loading state
    
    private let supabaseService = SupabaseService.shared
    private lazy var musicServiceManager = MusicServiceManager.shared
    private let loadingStateManager = LoadingStateManager.shared
    private let authService = AuthService.shared
    private var cancellables = Set<AnyCancellable>()
    
    // Task management to prevent duplicate execution
    private var loadDataTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    
    // Enhanced caching with longer durations for different data types
    private var lastRecentlyPlayedFetch: Date?
    private var lastFollowingActivityFetch: Date?
    private var recentlyPlayedCacheDuration: TimeInterval = 300 // 5 minutes
    private var followingActivityCacheDuration: TimeInterval = 180 // 3 minutes
    
    // Add a flag to ensure data is loaded only once
    private var hasLoadedInitialData = false
    
    // Pagination state
    private let pageSize = 20
    private var currentPage = 0
    private var hasMoreFollowingActivity = true
    private var isLoadingMoreActivity = false
    // FOR YOU pagination state
    private let forYouPageSize = 20
    private var forYouCurrentPage = 0
    private var hasMoreForYouActivity = true
    private var isLoadingMoreForYouActivity = false
    // FOR YOU caching
    private var forYouTopTimestamp: Date?
    private let forYouCacheKey = "cached_for_you_activity"
    private let forYouCacheTimeKey = "cached_for_you_activity_time"
    private let forYouCacheDuration: TimeInterval = 60 // 1 minute (reduced to keep feed fresh)
    private var lastForYouFullFetch: Date? = nil
    private var forYouAutoRefreshTask: Task<Void, Never>? = nil
    
    // Computed properties from managers
    var isLoading: Bool { loadingStateManager.isLoading }
    var error: String? { loadingStateManager.error }
    var isSyncing: Bool { musicServiceManager.isSyncing }
    var isPostingContent: Bool { isPostingReview || isPostingDiscovery }
    
    // Performance tracking
    private var performanceMetrics: [String: TimeInterval] = [:]

    init() {
        setupNotificationObservers()
        
        // Preload critical data in background
        Task {
            await preloadCriticalData()
        }
        
        // Start lightweight periodic For You delta refresh to keep it fresh while app is active
        startForYouAutoRefreshCycle()
    }
    
    deinit {
        forYouAutoRefreshTask?.cancel()
    }

    // MARK: - For You Auto Refresh Control
    func startForYouAutoRefreshCycle() {
        forYouAutoRefreshTask?.cancel()
        forYouAutoRefreshTask = Task.detached { [weak self] in
            while !(Task.isCancelled) {
                try? await Task.sleep(nanoseconds: 15_000_000_000) // 15 seconds
                await MainActor.run {
                    guard let self = self else { return }
                    Task { await self.refreshForYouDelta() }
                }
            }
        }
    }
    func pauseForYouAutoRefresh() -> Bool {
        let wasRunning = forYouAutoRefreshTask != nil
        forYouAutoRefreshTask?.cancel()
        forYouAutoRefreshTask = nil
        return wasRunning
    }
    func resumeForYouAutoRefreshIfNeeded(_ wasRunning: Bool) {
        if wasRunning {
            startForYouAutoRefreshCycle()
        }
    }

    /// Coordinated manual refresh for For You: pause auto, prune top-N, then delta/full, resume auto.
    func manualForYouRefreshPruneThenDeltaOrFull(maxValidateCount: Int = 20) async {
        // Prevent overlapping manual orchestrations
        if let existing = refreshTask { _ = await existing.value; return }
        let task = Task {
            let wasRunning = pauseForYouAutoRefresh()
            defer { resumeForYouAutoRefreshIfNeeded(wasRunning) }
            // Validate/prune top few items first to ensure immediate correctness
            await validateTopForYouItemsExistence(maxCount: maxValidateCount)
            // Run delta with 2-minute full-fetch gate logic inside
            await refreshForYouDelta(isManualRefresh: false)
        }
        refreshTask = task
        _ = await task.value
        refreshTask = nil
    }
    
    private func setupNotificationObservers() {
        // Observe review deletions to update feed immediately
        NotificationCenter.default.publisher(for: .reviewDeleted)
            .sink { [weak self] notif in
                guard let self = self else { return }
                let deletedId: String? = {
                    if let idStr = notif.object as? String { return idStr }
                    if let idUuid = notif.object as? UUID { return idUuid.uuidString }
                    return nil
                }()
                guard let deletedId = deletedId else { return }
                Task { @MainActor in
                    // Immediately remove from Following feed arrays
                    self.followingActivity.removeAll { item in
                        if case .review(let review, _) = item {
                            return review.id.uuidString == deletedId
                        }
                        return false
                    }
                    self.displayedFollowingActivity.removeAll { item in
                        if case .review(let review, _) = item {
                            return review.id.uuidString == deletedId
                        }
                        return false
                    }
                    
                    // Also update the cache that the UI actually renders from
                    HomeViewCacheManager.shared.cachedFollowingActivity.removeAll { item in
                        if case .review(let review, _) = item {
                            return review.id.uuidString == deletedId
                        }
                        return false
                    }
                    
                    // Also remove from For You arrays so UI stays in sync there too
                    self.forYouActivity.removeAll { item in
                        if case .review(let review, _) = item {
                            return review.id.uuidString == deletedId
                        }
                        return false
                    }
                    self.displayedForYouActivity.removeAll { item in
                        if case .review(let review, _) = item {
                            return review.id.uuidString == deletedId
                        }
                        return false
                    }
                    // Recompute displayed For You list to maintain pagination/count
                    let desiredForYouCount = self.displayedForYouActivity.count
                    self.displayedForYouActivity = Array(self.forYouActivity.prefix(desiredForYouCount))
                    self.forYouTopTimestamp = self.forYouActivity.first?.timestamp
                    self.cacheForYouActivity(Array(self.forYouActivity.prefix(40)))

                    // Recompute displayed list to maintain pagination
                    self.displayedFollowingActivity = Array(self.followingActivity.prefix(self.currentPage * self.pageSize))
                    
                    // Mark cache as fresh to prevent immediate background refresh
                    HomeViewCacheManager.shared.bumpFeedCacheFreshness()
                }
            }
            .store(in: &cancellables)
        
        // Observe discovery deletions to update feed immediately
        NotificationCenter.default.publisher(for: .discoveryDeleted)
            .sink { [weak self] notif in
                guard let self = self else { return }
                // Accept both String and UUID identifiers
                let deletedId: String? = {
                    if let idStr = notif.object as? String { return idStr }
                    if let idUuid = notif.object as? UUID { return idUuid.uuidString }
                    return nil
                }()
                guard let deletedId = deletedId else { return }
                Task { @MainActor in
                    // Immediately remove from Following feed arrays
                    self.followingActivity.removeAll { item in
                        if case .discovery(let discovery, _) = item {
                            let shouldRemove = discovery.id.uuidString == deletedId
                            if shouldRemove {
                            }
                            return shouldRemove
                        }
                        return false
                    }
                    self.displayedFollowingActivity.removeAll { item in
                        if case .discovery(let discovery, _) = item {
                            return discovery.id.uuidString == deletedId
                        }
                        return false
                    }
                    
                    // Also update the cache that the UI actually renders from
                    HomeViewCacheManager.shared.cachedFollowingActivity.removeAll { item in
                        if case .discovery(let discovery, _) = item {
                            return discovery.id.uuidString == deletedId
                        }
                        return false
                    }
                    
                    // Also remove from For You arrays so UI stays in sync there too
                    self.forYouActivity.removeAll { item in
                        if case .discovery(let disc, _) = item {
                            return disc.id.uuidString == deletedId
                        }
                        return false
                    }
                    self.displayedForYouActivity.removeAll { item in
                        if case .discovery(let disc, _) = item {
                            return disc.id.uuidString == deletedId
                        }
                        return false
                    }
                    // Recompute displayed For You list to maintain pagination/count
                    let desiredForYouCount = self.displayedForYouActivity.count
                    self.displayedForYouActivity = Array(self.forYouActivity.prefix(desiredForYouCount))
                    self.forYouTopTimestamp = self.forYouActivity.first?.timestamp
                    self.cacheForYouActivity(Array(self.forYouActivity.prefix(40)))

                    // Recompute displayed list to maintain pagination
                    self.displayedFollowingActivity = Array(self.followingActivity.prefix(self.currentPage * self.pageSize))
                    
                    // Mark cache as fresh to prevent immediate background refresh
                    HomeViewCacheManager.shared.bumpFeedCacheFreshness()
                }
            }
            .store(in: &cancellables)

        // Observe new reposts
        NotificationCenter.default.publisher(for: .repostCreated)
            .sink { [weak self] _ in
                guard let self = self else { return }
                Task {
                    await self.fetchFollowingActivityOptimized()
                }
            }
            .store(in: &cancellables)
        
        // Observe repost deletions (unreposting) for immediate Following feed updates
        NotificationCenter.default.publisher(for: .repostDeleted)
            .sink { [weak self] notif in
                guard let self = self else { return }
                Task { @MainActor in
                    // Extract repost deletion info
                    guard let repostInfo = notif.object as? RepostDeletionInfo else { return }
                    
                    // Immediately remove repost from Following feed arrays
                    self.followingActivity.removeAll { item in
                        if case .repost(let repost) = item {
                            return repost.contentId == repostInfo.contentId && repost.userId == repostInfo.userId
                        }
                        return false
                    }
                    self.displayedFollowingActivity.removeAll { item in
                        if case .repost(let repost) = item {
                            return repost.contentId == repostInfo.contentId && repost.userId == repostInfo.userId
                        }
                        return false
                    }
                    
                    // Also update the cache that the UI actually renders from
                    HomeViewCacheManager.shared.removeRepostFromCache(contentId: repostInfo.contentId, userId: repostInfo.userId)
                    
                    // Recompute displayed list to maintain pagination
                    self.displayedFollowingActivity = Array(self.followingActivity.prefix(self.currentPage * self.pageSize))
                    
                    // Mark cache as fresh to prevent immediate background refresh
                    HomeViewCacheManager.shared.bumpFeedCacheFreshness()
                }
            }
            .store(in: &cancellables)

        // Observe when a review starts being posted
        NotificationCenter.default.publisher(for: .reviewPostingStarted)
            .sink { [weak self] notif in
                guard let self = self else { return }
                Task { @MainActor in
                    self.isPostingReview = true
                    if let reviewId = notif.object as? String {
                        self.pendingReviewId = reviewId
                    }
                }
            }
            .store(in: &cancellables)

        // Observe when a review posting fails
        NotificationCenter.default.publisher(for: .reviewPostingFailed)
            .sink { [weak self] notif in
                guard let self = self else { return }
                Task { @MainActor in
                    self.isPostingReview = false
                    self.pendingReviewId = nil
                }
            }
            .store(in: &cancellables)

        // Observe when a discovery starts being posted
        NotificationCenter.default.publisher(for: .discoveryPostingStarted)
            .sink { [weak self] notif in
                guard let self = self else { return }
                Task { @MainActor in
                    self.isPostingDiscovery = true
                    if let discoveryId = notif.object as? String {
                        self.pendingDiscoveryId = discoveryId
                    }
                }
            }
            .store(in: &cancellables)

        // Observe when a discovery posting fails
        NotificationCenter.default.publisher(for: .discoveryPostingFailed)
            .sink { [weak self] notif in
                guard let self = self else { return }
                Task { @MainActor in
                    self.isPostingDiscovery = false
                    self.pendingDiscoveryId = nil
                }
            }
            .store(in: &cancellables)

        // CENTRALIZED: Listen for recent plays updates from HomeViewCacheManager
        NotificationCenter.default.publisher(for: .recentPlaysUpdated)
            .sink { [weak self] notif in
                guard let self = self else { return }
                Task { @MainActor in
                    // Update from the centralized cache instead of fetching again
                    if let cachedSongs = self.loadCachedRecentlyPlayed() {
                        self.recentlyPlayed = cachedSongs
                    }
                }
            }
            .store(in: &cancellables)

        // Observe when a review creation completes (fallback refresh if targeted update fails)
        NotificationCenter.default.publisher(for: .reviewCreated)
            .sink { [weak self] notif in
                guard let self = self else { return }
                Task { @MainActor in
                    self.invalidateForYouCache()
                    await self.fetchForYouActivityOptimized()
                }
            }
            .store(in: &cancellables)
        
        // Observe review updates with actual data to insert into feed
        NotificationCenter.default.publisher(for: .reviewUpdated)
            .sink { [weak self] notif in
                guard let self = self else { return }
                Task { @MainActor in
                    guard let fav = notif.object as? UserFavorite else { 
                        return 
                    }
                    
                    // Ensure we have a profile attached
                    let profile: Profile
                    if let userProfile = fav.user {
                        profile = userProfile
                    } else if let current = try? await ProfileService.shared.fetchCurrentUserProfileAsync() {
                        profile = current
                    } else { return }
                    var favWithUser = fav
                    favWithUser.user = profile
                    let newItem: FeedItem = .review(favWithUser, profile)
                    
                    // Remove any existing item with same ID
                    self.followingActivity.removeAll { $0.id == newItem.id }
                    self.displayedFollowingActivity.removeAll { $0.id == newItem.id }
                    
                    // Insert at the top
                    self.followingActivity.insert(newItem, at: 0)
                    self.displayedFollowingActivity.insert(newItem, at: 0)
                    
                    // CRITICAL FIX: Also update the cache that the UI actually renders from
                    HomeViewCacheManager.shared.cachedFollowingActivity.removeAll { $0.id == newItem.id }
                    HomeViewCacheManager.shared.cachedFollowingActivity.insert(newItem, at: 0)
                    HomeViewCacheManager.shared.bumpFeedCacheFreshness()
                    
                    // Mirror UX for For You feed: insert immediately at the top
                    self.forYouActivity.removeAll { $0.id == newItem.id }
                    self.displayedForYouActivity.removeAll { $0.id == newItem.id }
                    self.forYouActivity.insert(newItem, at: 0)
                    let desiredForYouCount = max(self.displayedForYouActivity.count, self.forYouPageSize)
                    self.displayedForYouActivity = Array(self.forYouActivity.prefix(desiredForYouCount))
                    // Keep For You delta baseline up to date and persist cache so warm loads include the new item
                    self.forYouTopTimestamp = self.forYouActivity.first?.timestamp
                    self.cacheForYouActivity(Array(self.forYouActivity.prefix(40)))
                    
                    // Clear posting state now that review has been successfully inserted
                    self.isPostingReview = false
                    self.pendingReviewId = nil
                    
                    // Mark first review completed
                    if let uid = self.currentUserID {
                        UserDefaults.standard.set(true, forKey: "first_review_completed_\(uid.uuidString)")
                        self.showFirstReviewPrompt = false
                        self.tutorialPhase = .none
                        
                        // Invalidate profile cache to ensure fresh tutorial state is fetched
                        ProfileService.shared.invalidateCurrentUserProfileCache()
                        SharedDataManager.shared.invalidateProfileCache()
                        
                        // Non-destructive background refresh to remove tutorial content without cache wipe
                        Task {
                            await HomeViewCacheManager.shared.gentleRefreshAllData()
                        }
                        
                        Task.detached(priority: .background) {
                            do {
                                try await SupabaseService.shared.client
                                    .from("profiles")
                                    .update(["first_review_completed": true])
                                    .eq("id", value: uid.uuidString)
                                    .execute()
                                // Clear any previous database failure flag since this update succeeded
                                UserDefaults.standard.removeObject(forKey: "db_update_failed_\(uid.uuidString)")
                            } catch {
                                // Mark that database update failed so we don't override UserDefaults later
                                UserDefaults.standard.set(true, forKey: "db_update_failed_\(uid.uuidString)")
                            }
                        }
                    }
                    // Posting complete – clear indicator
                    self.isPostingReview = false
                    self.pendingReviewId = nil
                    
                }
            }
            .store(in: &cancellables)

        // Observe when a discovery creation completes (immediate feedback)
        NotificationCenter.default.publisher(for: .discoveryCreated)
            .sink { [weak self] notif in
                guard let self = self else { return }
                Task { @MainActor in
                    self.isPostingDiscovery = false
                    self.pendingDiscoveryId = nil
                    self.invalidateForYouCache()
                    await self.fetchForYouActivityOptimized()
                }
            }
            .store(in: &cancellables)

        // Observe discovery updates with actual data to insert into feed
        NotificationCenter.default.publisher(for: .discoveryUpdated)
            .sink { [weak self] notif in
                guard let self = self else { return }
                Task { @MainActor in
                    guard let disc = notif.object as? Discovery else { return }
                    
                    let profile: Profile
                    if let userProfile = disc.user {
                        profile = userProfile
                    } else if let current = try? await ProfileService.shared.fetchCurrentUserProfileAsync() {
                        profile = current
                    } else { return }
                    var discWithUser = disc
                    discWithUser.user = profile
                    let item: FeedItem = .discovery(discWithUser, profile)
                    
                    // Remove any existing item with same ID
                    self.followingActivity.removeAll { $0.id == item.id }
                    self.displayedFollowingActivity.removeAll { $0.id == item.id }
                    
                    // Insert at the top
                    self.followingActivity.insert(item, at: 0)
                    self.displayedFollowingActivity.insert(item, at: 0)
                    
                    // Mirror UX for For You feed: insert immediately at the top
                    self.forYouActivity.removeAll { $0.id == item.id }
                    self.displayedForYouActivity.removeAll { $0.id == item.id }
                    self.forYouActivity.insert(item, at: 0)
                    let desiredForYouCount = max(self.displayedForYouActivity.count, self.forYouPageSize)
                    self.displayedForYouActivity = Array(self.forYouActivity.prefix(desiredForYouCount))
                    // Keep For You delta baseline up to date and persist cache so warm loads include the new item
                    self.forYouTopTimestamp = self.forYouActivity.first?.timestamp
                    self.cacheForYouActivity(Array(self.forYouActivity.prefix(40)))
                    // Also keep the cache that the Following UI renders from fresh
                    HomeViewCacheManager.shared.cachedFollowingActivity.removeAll { $0.id == item.id }
                    HomeViewCacheManager.shared.cachedFollowingActivity.insert(item, at: 0)
                    HomeViewCacheManager.shared.bumpFeedCacheFreshness()
                    
                }
            }
            .store(in: &cancellables)
    }
    
    /// Preload critical data in background to improve initial load performance
    private func preloadCriticalData() async {
        // Preload user ID
        if let userId = authService.session?.user.id {
            await MainActor.run {
                self.currentUserID = userId
                let firstReviewDone = UserDefaults.standard.bool(forKey: "first_review_completed_\(userId.uuidString)")
                self.showFirstReviewPrompt = !firstReviewDone
                self.tutorialPhase = self.showFirstReviewPrompt ? .feedIntro : .none
                if self.showFirstReviewPrompt {
                    NotificationCenter.default.post(name: NSNotification.Name("TutorialPhaseChanged"), object: TutorialPhase.feedIntro)
                    #if DEBUG
                    print("[Tutorial] Initial activation -> feedIntro (preloadCriticalData)")
                    #endif
                }

            }
            
            // Check first review completion status with database as source of truth
            await checkFirstReviewCompletionStatus(userId: userId)
        }
        
        // Preload recently played from cache if available
        if let cachedSongs = loadCachedRecentlyPlayed() {
            await MainActor.run {
                self.recentlyPlayed = cachedSongs
            }
        }

        // Preload For You from cache if available (instant first paint)
        if let cachedForYou = loadCachedForYouActivity() {
            await MainActor.run {
                self.forYouActivity = cachedForYou
                self.displayedForYouActivity = Array(cachedForYou.prefix(self.forYouPageSize))
                self.forYouCurrentPage = 1
                self.hasMoreForYouActivity = cachedForYou.count > self.forYouPageSize
                self.forYouTopTimestamp = cachedForYou.first?.timestamp
            }
        }
    }
    
    /// Check first review completion status with database as source of truth
    private func checkFirstReviewCompletionStatus(userId: UUID) async {
        let userDefaultsKey = "first_review_completed_\(userId.uuidString)"
        let userDefaultsValue = UserDefaults.standard.bool(forKey: userDefaultsKey)
        let dbUpdateFailed = UserDefaults.standard.bool(forKey: "db_update_failed_\(userId.uuidString)")
        
        // If we know the database update failed, trust UserDefaults instead
        if dbUpdateFailed && userDefaultsValue {
            await MainActor.run {
                self.showFirstReviewPrompt = false
                self.tutorialPhase = .none
            }
            return
        }
        
        do {
            // Fetch current user profile to get database value
            let profile = try await ProfileService.shared.fetchCurrentUserProfileAsync()
            let databaseValue = profile.first_review_completed ?? false
            
            // Use database as source of truth
            let firstReviewDone = databaseValue
            
            // Sync UserDefaults with database if they differ (but only if database wasn't previously failing)
            if userDefaultsValue != databaseValue && !dbUpdateFailed {
                UserDefaults.standard.set(databaseValue, forKey: userDefaultsKey)
            }
            
            // If database updates have been failing, trust UserDefaults
            let finalDecision = dbUpdateFailed ? userDefaultsValue : firstReviewDone
            
            await MainActor.run {
                self.showFirstReviewPrompt = !finalDecision
                self.tutorialPhase = self.showFirstReviewPrompt ? .feedIntro : .none
                if self.showFirstReviewPrompt {
                    NotificationCenter.default.post(name: NSNotification.Name("TutorialPhaseChanged"), object: TutorialPhase.feedIntro)
                    #if DEBUG
                    print("[Tutorial] Activation -> feedIntro (db source)")
                    #endif
                }
            }
            
        } catch {
            // Fallback to UserDefaults on error
            await MainActor.run {
                self.showFirstReviewPrompt = !userDefaultsValue
                self.tutorialPhase = self.showFirstReviewPrompt ? .feedIntro : .none
                if self.showFirstReviewPrompt {
                    NotificationCenter.default.post(name: NSNotification.Name("TutorialPhaseChanged"), object: TutorialPhase.feedIntro)
                    #if DEBUG
                    print("[Tutorial] Activation -> feedIntro (fallback)")
                    #endif
                }
            }
        }
    }
    
    func loadInitialData() async {
        guard !hasLoadedInitialData else { return }
        hasLoadedInitialData = true
        
        // Clear any stale posting states on initial load
        await MainActor.run {
            self.isPostingReview = false
            self.isPostingDiscovery = false
            self.pendingReviewId = nil
            self.pendingDiscoveryId = nil
        }
        
        let startTime = Date()
        await loadAllDataParallel()
        
        let loadTime = Date().timeIntervalSince(startTime)
        performanceMetrics["initial_load"] = loadTime
    }
    
    /// Load critical data first for immediate display (feed content only)
    func loadCriticalDataFirst() async {
        guard !hasLoadedInitialData else { return }
        hasLoadedInitialData = true
        
        isHomeFeedLoading = true
        let startTime = Date()
        
        await PerformanceTracker.time("HomeViewModel.loadCriticalDataFirst") {
            // PHASE 1 OPTIMIZATION: Only load the essential data needed to show content immediately
            // Prioritize feed content over everything else - load in parallel for maximum speed
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    await PerformanceTracker.time("HomeViewModel.fetchFollowingActivity") {
                        await self.fetchFollowingActivityOptimized()
                    }
                }
                // Load For You either from cache or network quickly
                group.addTask {
                    let shouldFetchFresh = await MainActor.run { self.forYouActivity.isEmpty }
                    if shouldFetchFresh {
                        await self.fetchForYouActivityOptimized()
                    } else {
                        // Try a quick delta refresh to bring in any new content
                        await self.refreshForYouDelta()
                    }
                }
                
                // PHASE 1 OPTIMIZATION: Defer Apple Music auth check to background (not critical for UI)
                group.addTask {
                    Task.detached(priority: .background) {
                        await PerformanceTracker.time("HomeViewModel.checkAppleMusicAuth") {
                            await self.checkAppleMusicAuthStatus()
                        }
                    }
                }
            }
        }
        
        let loadTime = Date().timeIntervalSince(startTime)
        performanceMetrics["critical_load"] = loadTime
        isHomeFeedLoading = false
    }
    
    /// PHASE 1 OPTIMIZATION: Load enhancement data in background (recently played, avatars, etc.)
    func loadEnhancementDataInBackground() async {
        await PerformanceTracker.time("HomeViewModel.loadEnhancementDataInBackground") {
            // Load non-critical data that enhances the experience
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    await PerformanceTracker.time("HomeViewModel.fetchRecentlyPlayed") {
                        await self.fetchRecentlyPlayedOptimized()
                    }
                }
                
                // PHASE 1 OPTIMIZATION: Load Apple Music auth in background
                group.addTask {
                    await PerformanceTracker.time("HomeViewModel.checkAppleMusicAuth") {
                        await self.checkAppleMusicAuthStatus()
                    }
                }
            }
        }
        
        // Update last fetch times
        let now = Date()
        lastRecentlyPlayedFetch = now
        lastFollowingActivityFetch = now
    }

    /// Optimized parallel data loading for better performance
    func loadAllDataParallel() async {
        // Check if we can use cached data
        if canUseCachedData() {
            return
        }

        await PerformanceTracker.time("HomeViewModel.loadAllDataParallel") {
            // Perform lightweight sync if needed (in background)
            if musicServiceManager.hasAnyConnection && musicServiceManager.needsSync {
                Task.detached {
                    await self.musicServiceManager.quickSync()
                }
            }
            
            // Load data in parallel for maximum speed
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    await PerformanceTracker.time("HomeViewModel.fetchRecentlyPlayed") {
                        await self.fetchRecentlyPlayedOptimized()
                    }
                }
                
                group.addTask {
                    await PerformanceTracker.time("HomeViewModel.fetchFollowingActivity") {
                        await self.fetchFollowingActivityOptimized()
                    }
                }
                
                // Preload For You feed in background
                group.addTask {
                    await PerformanceTracker.time("HomeViewModel.fetchForYouActivity") {
                        let shouldFetchFresh = await MainActor.run { self.forYouActivity.isEmpty }
                        if shouldFetchFresh { await self.fetchForYouActivityOptimized() } else { await self.refreshForYouDelta() }
                    }
                }
                
                group.addTask {
                    await PerformanceTracker.time("HomeViewModel.checkAppleMusicAuth") {
                        await self.checkAppleMusicAuthStatus()
                    }
                }
            }
        }

        // Update last fetch times
        let now = Date()
        lastRecentlyPlayedFetch = now
        lastFollowingActivityFetch = now
    }
    
    private func canUseCachedData() -> Bool {
        let now = Date()
        
        // Check if recently played cache is still valid
        let recentlyPlayedCacheValid = lastRecentlyPlayedFetch != nil &&
            now.timeIntervalSince(lastRecentlyPlayedFetch!) < recentlyPlayedCacheDuration &&
            !recentlyPlayed.isEmpty
        
        // Check if following activity cache is still valid
        let followingActivityCacheValid = lastFollowingActivityFetch != nil &&
            now.timeIntervalSince(lastFollowingActivityFetch!) < followingActivityCacheDuration &&
            !followingActivity.isEmpty
        
        return recentlyPlayedCacheValid && followingActivityCacheValid
    }
    
    private func loadCachedRecentlyPlayed() -> [Song]? {
        // Try to load from UserDefaults cache
        guard let data = UserDefaults.standard.data(forKey: "cached_recently_played"),
              let cached = try? JSONDecoder().decode([Song].self, from: data) else {
            return nil
        }
        
        // Check if cache is still valid
        if let cacheTime = UserDefaults.standard.object(forKey: "cached_recently_played_time") as? Date,
           Date().timeIntervalSince(cacheTime) < recentlyPlayedCacheDuration {
            return cached
        }
        
        return nil
    }
    
    private func cacheRecentlyPlayed(_ songs: [Song]) {
        do {
            let data = try JSONEncoder().encode(songs)
            UserDefaults.standard.set(data, forKey: "cached_recently_played")
            UserDefaults.standard.set(Date(), forKey: "cached_recently_played_time")
        } catch {
        }
    }
    
    /// Optimized recently played fetching with caching
    private func fetchRecentlyPlayedOptimized() async {
        do {
            let startTime = Date()
            let songs = try await musicServiceManager.getRecentlyPlayed(limit: 30)
            
            await MainActor.run {
                self.recentlyPlayed = songs
                self.cacheRecentlyPlayed(songs)
            }
            
            let fetchTime = Date().timeIntervalSince(startTime)
            performanceMetrics["recently_played_fetch"] = fetchTime
        } catch {
            // Try to use cached data on error
            if let cachedSongs = loadCachedRecentlyPlayed() {
                await MainActor.run {
                    self.recentlyPlayed = cachedSongs
                }
            } else {
                await MainActor.run {
                    self.recentlyPlayed = []
                }
                loadingStateManager.setError("Failed to load recently played")
            }
        }
    }
    
    /// Optimized following activity with database-level pagination
    private func fetchFollowingActivityOptimized() async {
        let maxRetries = 1
        var attempt = 0
        
        // Clear previous errors on a new attempt
        await MainActor.run {
            self.homeFeedError = nil
        }
        
        while attempt <= maxRetries {
            do {
                let startTime = Date()
                guard let currentUserId = authService.session?.user.id else {
                    await MainActor.run {
                        self.followingActivity = []
                        self.displayedFollowingActivity = []
                    }
                    return
                }

                // Get following users (cached if possible)
                let followingUsers = try await RelationshipService.shared.fetchFollowing(for: currentUserId)
                var userIdsToFetch = followingUsers.map { $0.id }
                userIdsToFetch.append(currentUserId.uuidString)

                // Fetch data in parallel with optimized queries
                let (allHistory, allReviews, discoveries) = await withTaskGroup(of: (String, Any?).self) { group in
                    group.addTask {
                        do {
                            let history = try await ListeningHistoryService.shared.getRecentActivityForUsers(
                                userIds: userIdsToFetch.compactMap(UUID.init)
                            )
                            return ("history", history)
                        } catch {
                            return ("history", nil)
                        }
                    }
                    
                    group.addTask {
                        do {
                            let reviews = try await self.supabaseService.fetchRecentReviewsFromUsers(
                                userIdsToFetch.compactMap(UUID.init),
                                currentUserId: self.currentUserID
                            )
                            return ("reviews", reviews)
                        } catch {
                            return ("reviews", nil)
                        }
                    }
                    
                    group.addTask {
                        do {
                            let discoveries = try await DiscoveryService.shared.fetchDiscoveries(limit: 50, currentUserId: self.currentUserID)
                            return ("discoveries", discoveries)
                        } catch {
                            return ("discoveries", nil)
                        }
                    }
                    
                    var results: [String: Any?] = [:]
                    for await (key, value) in group {
                        results[key] = value
                    }
                    
                    let history = results["history"] as? [ListeningHistory] ?? []
                    let reviews = results["reviews"] as? [UserFavorite] ?? []
                    let discoveries = results["discoveries"] as? [Discovery] ?? []
                    
                    return (history, reviews, discoveries)
                }

                // Fetch reposts in parallel
                async let repostsTask: [Repost] = fetchRecentReposts(userIds: userIdsToFetch)

                let reposts = await repostsTask

                // Process results efficiently
                var processedFeed = await processActivityFeed(
                    history: allHistory,
                    reviews: allReviews,
                    discoveries: discoveries,
                    reposts: reposts,
                    userIdsToFetch: userIdsToFetch
                )
                // Prepend sample content for first-time users
                if self.showFirstReviewPrompt {
                    processedFeed.insert(contentsOf: SampleContent.items, at: 0)
                }

                await MainActor.run {
                    self.followingActivity = processedFeed
                    self.displayedFollowingActivity = Array(processedFeed.prefix(self.pageSize))
                    self.currentPage = 1
                    self.hasMoreFollowingActivity = processedFeed.count > self.pageSize
                    #if DEBUG
                    let __total_ms = Date().timeIntervalSince(startTime) * 1000
                    print(String(format: "PERF HomeViewModel.fetchFollowingActivity: %.1f ms", __total_ms))
                    #endif
                }

                let fetchTime = Date().timeIntervalSince(startTime)
                performanceMetrics["following_activity_fetch"] = fetchTime
                
                // If successful, break the loop
                return
                
            } catch {
                attempt += 1
                if attempt > maxRetries {
                    await MainActor.run {
                        self.homeFeedError = "Failed to load feed. Please check your connection and try again."
                        if self.followingActivity.isEmpty {
                            self.followingActivity = []
                            self.displayedFollowingActivity = []
                        }
                    }
                } else {
                    // Wait before retrying
                    try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
                }
            }
        }
    }
    
    /// Process activity feed data efficiently
    private func processActivityFeed(
        history: [ListeningHistory],
        reviews: [UserFavorite],
        discoveries: [Discovery],
        reposts: [Repost],
        userIdsToFetch: [String]
    ) async -> [FeedItem] {
        // Filter and process data efficiently
        let intentionalHistory = history.filter { $0.shareType != .routine }
        let meaningfulReviews = reviews.filter { review in
            let hasReviewText = review.review != nil && !review.review!.isEmpty
            let hasRating = review.rating != nil && review.rating! > 0
            return hasReviewText || hasRating
        }
        
        let userIdsSet = Set(userIdsToFetch.map { $0.lowercased() })
        let followedDiscoveries = discoveries.filter { discovery in
            userIdsSet.contains(discovery.userId.lowercased())
        }
        
        // Create feed items
        var processedFeed: [FeedItem] = []
        
        processedFeed.append(contentsOf: intentionalHistory.map { FeedItem.listening($0) })
        processedFeed.append(contentsOf: meaningfulReviews.compactMap { review in
            review.user != nil ? FeedItem.review(review, review.user!) : nil
        })
        processedFeed.append(contentsOf: followedDiscoveries.compactMap { discovery in
            discovery.user != nil ? FeedItem.discovery(discovery, discovery.user!) : nil
        })

        processedFeed.append(contentsOf: reposts.map { FeedItem.repost($0) })
        
        // Sort by timestamp
        let sorted = processedFeed.sorted { $0.timestamp > $1.timestamp }
        // Note: Sample data handling has been moved to HomeViewCacheManager
        // Sync to cache so HomeView sees the update immediately
        await MainActor.run {
            HomeViewCacheManager.shared.cachedFollowingActivity = sorted
            NotificationCenter.default.post(name: .followingActivityUpdated, object: nil)
        }
        return sorted
    }
    
    func checkAppleMusicAuthStatus() async {
        appleMusicAuthStatus = await AppleMusicService.shared.authService.getCurrentAuthStatus()
    }
    
    /// Optimized refresh with parallel loading
    func refresh(force: Bool = false) async {
        // Prevent multiple refreshes from running simultaneously
        guard refreshTask == nil else {
            return await refreshTask?.value ?? ()
        }
        
        let task = Task {
            isHomeFeedLoading = true
            let startTime = Date()
            
            // Clear any stale posting states when refreshing
            await MainActor.run {
                self.isPostingReview = false
                self.isPostingDiscovery = false
                self.pendingReviewId = nil
                self.pendingDiscoveryId = nil
            }
            
            // If forced, clear caches
            if force {
                lastRecentlyPlayedFetch = nil
                lastFollowingActivityFetch = nil
                UserDefaults.standard.removeObject(forKey: "cached_recently_played")
                UserDefaults.standard.removeObject(forKey: "cached_recently_played_time")
            } else {
                // Check if refresh is needed
                if canUseCachedData() {
                    isHomeFeedLoading = false
                    return
                }
            }

            // Sync platforms first if needed
            if musicServiceManager.hasAnyConnection && musicServiceManager.needsSync {
                await musicServiceManager.syncAllPlatforms()
            }
            
            // Refresh content in parallel
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await self.fetchFollowingActivityOptimized() }
                group.addTask { 
                    // CENTRALIZED: Use HomeViewCacheManager for recent plays update
                    await HomeViewCacheManager.shared.updateRecentPlaysData()
                }
                group.addTask { await self.refreshForYouDelta(isManualRefresh: true) }
            }
            
            let refreshTime = Date().timeIntervalSince(startTime)
            performanceMetrics["refresh_time"] = refreshTime
            
            // Mark the refresh as complete
            refreshTask = nil
            isHomeFeedLoading = false
        }
        
        self.refreshTask = task
        await task.value
    }

    // MARK: - FOR YOU feed (global posts excluding reposts)
    /// Fetch global reviews (with content) and discoveries from all users, excluding reposts
    /// Applies basic block filtering both directions
    func fetchForYouActivityOptimized() async {
        guard !isForYouLoading else { return }
        isForYouLoading = true
        forYouFeedError = nil
        defer { isForYouLoading = false }

        do {
            let startTime = Date()
            let client = SupabaseService.shared.client

            // Get block lists for current user (both directions) to filter content
            var blockedUserIds = Set<String>()
            var usersWhoBlockedMe = Set<String>()
            if let currentId = authService.session?.user.id {
                do {
                    let blockedProfiles = try await BlockService.shared.getBlockedUsers(for: currentId)
                    blockedUserIds = Set(blockedProfiles.map { $0.id.lowercased() })
                } catch {}
                do {
                    let blockedMe = try await BlockService.shared.getUsersWhoBlockedMe(userId: currentId)
                    usersWhoBlockedMe = Set(blockedMe.map { $0.uuidString.lowercased() })
                } catch {}
            }

            // Fetch recent reviews from everyone (with content only)
            var allReviews: [UserFavorite] = try await client.database
                .from("reviews")
                .select("*, user:profiles!user_id(*)")
                .order("created_at", ascending: false)
                .limit(100)
                .execute()
                .value

            // Keep only meaningful reviews (text or rating) and exclude discovery shares (handled via discoveries table)
            allReviews = allReviews.filter { review in
                let hasContent = (review.review?.isEmpty == false) || (review.rating ?? 0) > 0
                var isDiscoveryShare = false
                if let meta = review.itemMetadata,
                   let data = meta.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let shareType = json["share_type"] as? String {
                    isDiscoveryShare = (shareType == "discovery")
                }
                // Respect block filters and require attached user
                let userId = review.user?.id.lowercased() ?? review.userId.lowercased()
                let isBlocked = blockedUserIds.contains(userId) || usersWhoBlockedMe.contains(userId)
                return hasContent && !isDiscoveryShare && !isBlocked && (review.user != nil)
            }

            // Fetch discoveries globally
            let discoveries = try await DiscoveryService.shared.fetchDiscoveries(limit: 100, currentUserId: self.currentUserID)
            let filteredDiscoveries = discoveries.filter { disc in
                guard let user = disc.user else { return false }
                let uid = user.id.lowercased()
                return !blockedUserIds.contains(uid) && !usersWhoBlockedMe.contains(uid)
            }

            // Build feed items (exclude reposts by construction)
            var items: [FeedItem] = []
            items.append(contentsOf: allReviews.compactMap { rev in
                guard let profile = rev.user else { return nil }
                return .review(rev, profile)
            })
            items.append(contentsOf: filteredDiscoveries.compactMap { disc in
                guard let profile = disc.user else { return nil }
                return .discovery(disc, profile)
            })

            // Sort by timestamp desc
            items.sort { $0.timestamp > $1.timestamp }

            await MainActor.run {
                self.forYouActivity = items
                self.displayedForYouActivity = Array(items.prefix(self.forYouPageSize))
                self.forYouCurrentPage = 1
                self.hasMoreForYouActivity = items.count > self.forYouPageSize
                self.forYouTopTimestamp = items.first?.timestamp
            }

            let fetchTime = Date().timeIntervalSince(startTime)
            self.performanceMetrics["for_you_fetch"] = fetchTime

            // Persist a small cache for fast warm loads
            cacheForYouActivity(Array(items.prefix(40)))
            
            // Prune any items that may have been deleted (safety net)
            await pruneDeletedForYouItems(source: "full_fetch")

        } catch {
            await MainActor.run {
                // Try to use cached data on error; if available, keep showing it without error
                if let cached = self.loadCachedForYouActivity(), !cached.isEmpty {
                    self.forYouFeedError = nil
                    // Do not overwrite current lists if they already have items; only fill if empty
                    if self.forYouActivity.isEmpty {
                        self.forYouActivity = cached
                        self.displayedForYouActivity = Array(cached.prefix(self.forYouPageSize))
                        self.forYouCurrentPage = 1
                        self.hasMoreForYouActivity = cached.count > self.forYouPageSize
                        self.forYouTopTimestamp = cached.first?.timestamp
                    }
                } else {
                    // No cache available – show error but keep any existing items intact
                    self.forYouFeedError = "Failed to load For You feed."
                    // Do NOT clear forYouActivity/displayedForYouActivity here to preserve last good state
                }
            }
        }
        // Also prune items that may have been deleted server-side
        await pruneDeletedForYouItems()
    }

    /// Pagination for For You feed
    func loadMoreForYouActivityIfNeeded(currentItem item: FeedItem) {
        guard let lastItem = displayedForYouActivity.last else { return }
        guard item.id == lastItem.id else { return }
        guard !isLoadingMoreForYouActivity else { return }
        guard hasMoreForYouActivity else { return }

        isLoadingMoreForYouActivity = true

        Task {
            let nextStart = displayedForYouActivity.count
            let nextEnd = min(nextStart + forYouPageSize, forYouActivity.count)
            if nextStart < forYouActivity.count {
                let nextSlice = forYouActivity[nextStart..<nextEnd]
                await MainActor.run {
                    self.displayedForYouActivity.append(contentsOf: nextSlice)
                    self.forYouCurrentPage += 1
                    self.hasMoreForYouActivity = nextEnd < self.forYouActivity.count
                    self.isLoadingMoreForYouActivity = false
                }
            } else {
                await MainActor.run {
                    self.isLoadingMoreForYouActivity = false
                    self.hasMoreForYouActivity = false
                }
            }
        }
    }

    // MARK: - For You delta refresh & caching
    private func cacheForYouActivity(_ items: [FeedItem]) {
        do {
            let data = try JSONEncoder().encode(items)
            UserDefaults.standard.set(data, forKey: forYouCacheKey)
            UserDefaults.standard.set(Date(), forKey: forYouCacheTimeKey)
        } catch {
        }
    }

    private func loadCachedForYouActivity() -> [FeedItem]? {
        guard let data = UserDefaults.standard.data(forKey: forYouCacheKey),
              let cached = try? JSONDecoder().decode([FeedItem].self, from: data) else {
            return nil
        }
        if let cacheTime = UserDefaults.standard.object(forKey: forYouCacheTimeKey) as? Date,
           Date().timeIntervalSince(cacheTime) < forYouCacheDuration {
            return cached
        }
        return nil
    }

    /// Fetch only new items since the current top timestamp and merge at the top.
    func refreshForYouDelta(isManualRefresh: Bool = false) async {
        // Clear any previous error so UI can show content after a successful delta
        await MainActor.run { self.forYouFeedError = nil }
        
        // For manual refreshes (pull-to-refresh), always check for deletions
        if isManualRefresh {
            print("[ForYou] Manual delta refresh started at \(Date())")
            await validateTopForYouItemsExistence(maxCount: 20)
        }
        
        // Occasional full refresh every ~2 minutes to ensure deletions are reflected
        if let lastFull = lastForYouFullFetch, Date().timeIntervalSince(lastFull) > 120 {
            print("[ForYou] Triggering full refresh due to 2-minute cadence at \(Date()) (last full was \(Int(Date().timeIntervalSince(lastFull)))s ago)")
            await fetchForYouActivityOptimized()
            await MainActor.run { lastForYouFullFetch = Date() }
            return
        }
        if lastForYouFullFetch == nil { await MainActor.run { lastForYouFullFetch = Date() } }
        
        // If no baseline, do a normal fetch
        guard let baseline = forYouTopTimestamp else {
            await fetchForYouActivityOptimized()
            return
        }
        do {
            let client = SupabaseService.shared.client
            let startTime = Date()

            // Fetch a small recent window and filter client-side to avoid SDK differences
            var recentReviews: [UserFavorite] = try await client.database
                .from("reviews")
                .select("*, user:profiles!user_id(*)")
                .order("created_at", ascending: false)
                .limit(50)
                .execute()
                .value

            recentReviews = recentReviews.filter { rev in
                let ts = rev.createdAt
                return ts > baseline && rev.user != nil && ((rev.review?.isEmpty == false) || (rev.rating ?? 0) > 0)
            }

            let recentDiscoveries = (try? await DiscoveryService.shared.fetchDiscoveries(limit: 50, currentUserId: self.currentUserID))?.filter { disc in
                disc.createdAt > baseline && disc.user != nil
            } ?? []

            var newItems: [FeedItem] = []
            newItems.append(contentsOf: recentReviews.compactMap { rev in rev.user != nil ? .review(rev, rev.user!) : nil })
            newItems.append(contentsOf: recentDiscoveries.compactMap { disc in disc.user != nil ? .discovery(disc, disc.user!) : nil })
            guard !newItems.isEmpty else { return }

            newItems.sort { $0.timestamp > $1.timestamp }

            await MainActor.run {
                // Dedup by id and prepend
                let existingIds = Set(self.forYouActivity.map { $0.id })
                let uniqueNew = newItems.filter { !existingIds.contains($0.id) }
                self.forYouActivity = uniqueNew + self.forYouActivity
                self.displayedForYouActivity = Array(self.forYouActivity.prefix(self.forYouPageSize))
                self.forYouTopTimestamp = self.forYouActivity.first?.timestamp
            }

            cacheForYouActivity(Array(self.forYouActivity.prefix(40)))

            let deltaMs = Date().timeIntervalSince(startTime) * 1000
            #if DEBUG
            print(String(format: "PERF ForYou delta merged: +%d items in %.1f ms", newItems.count, deltaMs))
            #endif
        } catch {
            // Silent failure
        }
        // Also prune items that may have been deleted server-side
        await pruneDeletedForYouItems(source: isManualRefresh ? "delta_refresh_manual" : "delta_refresh_auto")
    }

    /// Validate that the top few For You items still exist on the server and remove any that do not.
    /// This runs only during manual refreshes to keep the feed accurate with minimal overhead.
    private func validateTopForYouItemsExistence(maxCount: Int = 20) async {
        print("[ForYou] validateTop: Starting validation of top \(maxCount) items at \(Date())")
        do {
            let client = SupabaseService.shared.client
            // Snapshot the exact items the UI is showing at the top
            let snapshot: [FeedItem] = await MainActor.run { Array(self.displayedForYouActivity.prefix(maxCount)) }
            print("[ForYou] validateTop: Checking \(snapshot.count) items from displayedForYouActivity")
            guard !snapshot.isEmpty else { 
                print("[ForYou] validateTop: No items to validate, returning")
                return 
            }

            var reviewIds: [String] = []
            var discoveryIds: [String] = []
            for item in snapshot {
                switch item {
                case .review(let fav, _):
                    reviewIds.append(fav.id.uuidString)
                case .discovery(let disc, _):
                    discoveryIds.append(disc.id.uuidString)
                default:
                    continue
                }
            }

            struct IdRow: Decodable { let id: String }
            var existingReviewIds = Set<String>()
            var existingDiscoveryIds = Set<String>()

            if !reviewIds.isEmpty {
                let rows: [IdRow] = try await client.database
                    .from("reviews")
                    .select("id")
                    .in("id", values: reviewIds)
                    .execute()
                    .value
                existingReviewIds = Set(rows.map { $0.id.lowercased() })
            }
            if !discoveryIds.isEmpty {
                let rows: [IdRow] = try await client.database
                    .from("discoveries")
                    .select("id")
                    .in("id", values: discoveryIds)
                    .execute()
                    .value
                existingDiscoveryIds = Set(rows.map { $0.id.lowercased() })
            }

            let removedReviewIds = Set(reviewIds.map { $0.lowercased() }).subtracting(existingReviewIds)
            let removedDiscoveryIds = Set(discoveryIds.map { $0.lowercased() }).subtracting(existingDiscoveryIds)
            print("[ForYou] validateTop: Found \(reviewIds.count) reviews, \(discoveryIds.count) discoveries to check")
            print("[ForYou] validateTop: Server has \(existingReviewIds.count) existing reviews, \(existingDiscoveryIds.count) existing discoveries")
            print("[ForYou] validateTop: Will remove \(removedReviewIds.count) reviews, \(removedDiscoveryIds.count) discoveries")
            guard !removedReviewIds.isEmpty || !removedDiscoveryIds.isEmpty else { 
                print("[ForYou] validateTop: No items to remove, all items still exist on server")
                return 
            }

            await MainActor.run {
                let beforeCount = self.forYouActivity.count
                self.forYouActivity.removeAll { item in
                    switch item {
                    case .review(let fav, _):
                        return removedReviewIds.contains(fav.id.uuidString.lowercased())
                    case .discovery(let disc, _):
                        return removedDiscoveryIds.contains(disc.id.uuidString.lowercased())
                    default:
                        return false
                    }
                }
                // Keep displayed list consistent and cache updated
                let desiredCount = max(self.displayedForYouActivity.count, self.forYouPageSize)
                self.displayedForYouActivity = Array(self.forYouActivity.prefix(desiredCount))
                self.forYouTopTimestamp = self.forYouActivity.first?.timestamp
                self.cacheForYouActivity(Array(self.forYouActivity.prefix(40)))
                let afterCount = self.forYouActivity.count
                print("[ForYou] Manual refresh prune at \(Date()) removed=\(beforeCount - afterCount) (reviews=\(removedReviewIds.count), discoveries=\(removedDiscoveryIds.count))")
            }
        } catch {
            print("[ForYou] validateTop: Error during validation: \(error)")
            // If validation fails, do nothing; keep current UI intact
        }
    }
    
    /// Special refresh after posting that preserves recently posted content at the top
    private func refreshAfterPost() async {
        guard refreshTask == nil else { return }
        
        let task = Task {
            let startTime = Date()
            
            // Store the current top items (likely just posted)
            let currentTopItems = Array(followingActivity.prefix(3))
            
            // Refresh content but don't show loading since we want seamless UX
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await self.fetchFollowingActivityOptimized() }
                group.addTask { 
                    // CENTRALIZED: Use HomeViewCacheManager for recent plays update
                    await HomeViewCacheManager.shared.updateRecentPlaysData()
                }
            }
            
            // Ensure any recently posted items remain at the top
            let now = Date()
            let recentTimeThreshold = now.addingTimeInterval(-30) // 30 seconds
            
            await MainActor.run {
                // Filter out items that were recently posted and should stay at top
                var refreshedItems = self.followingActivity
                let recentItems = currentTopItems.filter { item in
                    item.timestamp >= recentTimeThreshold
                }
                
                if !recentItems.isEmpty {
                    // Remove recent items from refreshed data to avoid duplicates
                    for recentItem in recentItems {
                        refreshedItems.removeAll { $0.id == recentItem.id }
                    }
                    
                    // Put recent items back at the top
                    refreshedItems = recentItems + refreshedItems
                    
                    self.followingActivity = refreshedItems
                    self.displayedFollowingActivity = Array(refreshedItems.prefix(self.pageSize))
                }
            }
            
            let refreshTime = Date().timeIntervalSince(startTime)
            
            refreshTask = nil
        }
        
        self.refreshTask = task
        await task.value
    }
    
    /// Optimized pagination with background loading
    func loadMoreFollowingActivityIfNeeded(currentItem item: FeedItem) {
        guard let lastItem = displayedFollowingActivity.last else { return }
        guard item.id == lastItem.id else { return }
        guard !isLoadingMoreActivity else { return }
        guard hasMoreFollowingActivity else { return }
        
        isLoadingMoreActivity = true
        
        Task {
            let nextIndexStart = displayedFollowingActivity.count
            let nextIndexEnd = min(nextIndexStart + pageSize, followingActivity.count)
            
            if nextIndexStart < followingActivity.count {
                let nextSlice = followingActivity[nextIndexStart..<nextIndexEnd]
                
                await MainActor.run {
                    self.displayedFollowingActivity.append(contentsOf: nextSlice)
                    self.currentPage += 1
                    self.hasMoreFollowingActivity = nextIndexEnd < self.followingActivity.count
                    self.isLoadingMoreActivity = false
                }
            } else {
                await MainActor.run {
                    self.isLoadingMoreActivity = false
                    self.hasMoreFollowingActivity = false
                }
            }
        }
    }
    
    /// Get performance metrics for debugging
    func getPerformanceMetrics() -> [String: TimeInterval] {
        return performanceMetrics
    }
    
    // MARK: - Public helper
    func loadAllData() async {
        await loadAllDataParallel()
    }
    
    func fetchReview(byId reviewId: String) async -> UserFavorite? {
        return try? await SupabaseService.shared.client.database
            .from("reviews")
            .select(
                """
                *,
                user:profiles(*),
                song:songs(*)
                """
            )
            .eq("id", value: reviewId)
            .single()
            .execute()
            .value
    }

    /// Fetch recent reposts from followed users (and self)
    private func fetchRecentReposts(userIds: [String]) async -> [Repost] {
        do {
            let client = SupabaseService.shared.client
            let reposts: [Repost] = try await client.database
                .from("reposts")
                .select("id, user_id, content_type, content_id, created_at, user:profiles!user_id(*)")
                .in("user_id", values: userIds)
                .order("created_at", ascending: false)
                .limit(50)
                .execute()
                .value

            // Enrich with content
            var enriched: [Repost] = []
            for repost in reposts {
                switch repost.contentType {
                case .review:
                    if let review = try? await UnifiedReviewService.shared.fetchReviewById(repost.contentId) {
                        enriched.append(Repost(id: repost.id, userId: repost.userId, contentType: repost.contentType, contentId: repost.contentId, createdAt: repost.createdAt, content: review, discovery: nil, comment: nil, discoveryComment: nil, user: repost.user))
                    }
                case .discovery:
                    if let disc = try? await DiscoveryService.shared.fetchDiscoveryById(repost.contentId) {
                        enriched.append(Repost(id: repost.id, userId: repost.userId, contentType: repost.contentType, contentId: repost.contentId, createdAt: repost.createdAt, content: nil, discovery: disc, comment: nil, discoveryComment: nil, user: repost.user))
                    }
                case .comment:
                    // Skip comments for home feed for now
                    continue
                }
            }
            return enriched
        } catch {
            return []
        }
    }
    
    // MARK: - For You cache control
    func invalidateForYouCache() {
        forYouTopTimestamp = nil
        UserDefaults.standard.removeObject(forKey: forYouCacheKey)
        UserDefaults.standard.removeObject(forKey: forYouCacheTimeKey)
    }

    /// Remove items from the For You feed that no longer exist on the server (e.g., author deleted)
    private func pruneDeletedForYouItems(source: String = "unspecified") async {
        print("[ForYou] pruneDeletedForYouItems: Starting prune with source=\(source) at \(Date())")
        do {
            let client = SupabaseService.shared.client
            // Snapshot current feed on main actor
            let snapshot: [FeedItem] = await MainActor.run { self.forYouActivity }
            print("[ForYou] pruneDeletedForYouItems: Checking \(snapshot.count) total items in forYouActivity")
            // Collect up to 50 of each type from the top for efficiency
            var reviewIds: [String] = []
            var discoveryIds: [String] = []
            for item in snapshot.prefix(50) {
                switch item {
                case .review(let fav, _):
                    reviewIds.append(fav.id.uuidString)
                case .discovery(let disc, _):
                    discoveryIds.append(disc.id.uuidString)
                default:
                    continue
                }
            }
            struct IdRow: Decodable { let id: String }
            var existingReviewIds = Set<String>()
            var existingDiscoveryIds = Set<String>()
            if !reviewIds.isEmpty {
                let rows: [IdRow] = try await client.database
                    .from("reviews")
                    .select("id")
                    .in("id", values: reviewIds)
                    .execute()
                    .value
                existingReviewIds = Set(rows.map { $0.id.lowercased() })
            }
            if !discoveryIds.isEmpty {
                let rows: [IdRow] = try await client.database
                    .from("discoveries")
                    .select("id")
                    .in("id", values: discoveryIds)
                    .execute()
                    .value
                existingDiscoveryIds = Set(rows.map { $0.id.lowercased() })
            }
            let removedReviewIds = Set(reviewIds.map { $0.lowercased() }).subtracting(existingReviewIds)
            let removedDiscoveryIds = Set(discoveryIds.map { $0.lowercased() }).subtracting(existingDiscoveryIds)
            print("[ForYou] pruneDeletedForYouItems: Found \(reviewIds.count) reviews, \(discoveryIds.count) discoveries in top 50")
            print("[ForYou] pruneDeletedForYouItems: Server has \(existingReviewIds.count) existing reviews, \(existingDiscoveryIds.count) existing discoveries")
            print("[ForYou] pruneDeletedForYouItems: Will remove \(removedReviewIds.count) reviews, \(removedDiscoveryIds.count) discoveries")
            guard !removedReviewIds.isEmpty || !removedDiscoveryIds.isEmpty else { 
                print("[ForYou] pruneDeletedForYouItems: No items to remove from top 50, all still exist on server")
                return 
            }
            await MainActor.run {
                self.forYouActivity.removeAll { item in
                    switch item {
                    case .review(let fav, _):
                        return removedReviewIds.contains(fav.id.uuidString.lowercased())
                    case .discovery(let disc, _):
                        return removedDiscoveryIds.contains(disc.id.uuidString.lowercased())
                    default:
                        return false
                    }
                }
                // Keep displayed list consistent and cache updated
                let desiredCount = max(self.displayedForYouActivity.count, self.forYouPageSize)
                self.displayedForYouActivity = Array(self.forYouActivity.prefix(desiredCount))
                self.forYouTopTimestamp = self.forYouActivity.first?.timestamp
                self.cacheForYouActivity(Array(self.forYouActivity.prefix(40)))
                let totalRemoved = removedReviewIds.count + removedDiscoveryIds.count
                print("[ForYou] Prune (source=\(source)) at \(Date()) removed=\(totalRemoved) (reviews=\(removedReviewIds.count), discoveries=\(removedDiscoveryIds.count))")
            }
        } catch {
            print("[ForYou] pruneDeletedForYouItems: Error during pruning: \(error)")
            // Ignore pruning errors silently
        }
    }
}

fileprivate extension Array where Element == Song {
    func removingDuplicates() -> [Element] {
        var seen = Set<Element.ID>()
        return filter { seen.insert($0.id).inserted }
    }
} 
