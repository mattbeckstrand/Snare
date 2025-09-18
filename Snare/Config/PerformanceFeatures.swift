import Foundation

/// Centralized feature flags for performance experiments.
/// Toggle at runtime by editing defaults, or flip the defaults here.
enum PerformanceFeatures {
    // Avatar pipeline
    static var enableAvatarPrefetch: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableAvatarPrefetch") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableAvatarPrefetch") }
    }

    static var enableStableAvatarCacheKey: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableStableAvatarCacheKey") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableStableAvatarCacheKey") }
    }

    // HomeView first paint tuning
    static var staggerFollowingUsersAfterFirstPaint: Bool {
        get { UserDefaults.standard.object(forKey: "perf_staggerFollowingUsersAfterFirstPaint") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "perf_staggerFollowingUsersAfterFirstPaint") }
    }

    static var followingUsersStaggerMs: Int {
        get { UserDefaults.standard.object(forKey: "perf_followingUsersStaggerMs") as? Int ?? 800 }
        set { UserDefaults.standard.set(newValue, forKey: "perf_followingUsersStaggerMs") }
    }

    static var enableFollowingUsersDebounce: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableFollowingUsersDebounce") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableFollowingUsersDebounce") }
    }

    // Preserve cached HomeView data across launches to enable instant first paint
    static var preserveHomeViewCachesOnStartup: Bool {
        get { UserDefaults.standard.object(forKey: "perf_preserveHomeViewCachesOnStartup") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "perf_preserveHomeViewCachesOnStartup") }
    }

    // Artwork pipeline
    static var enableArtworkDualCacheKeys: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableArtworkDualCacheKeys") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableArtworkDualCacheKeys") }
    }

    static var enableItunesLookupThrottle: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableItunesLookupThrottle") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableItunesLookupThrottle") }
    }

    // Cache logging (sampled). Disable in production if noisy.
    static var enableCacheLogging: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableCacheLogging") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableCacheLogging") }
    }


    static var enablePerfLogging: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enablePerfLogging") as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enablePerfLogging") }
    }

    static var enableAvatarOrderLogging: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableAvatarOrderLogging") as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableAvatarOrderLogging") }
    }

    static var enableShareCardLogging: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableShareCardLogging") as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableShareCardLogging") }
    }

    static var enableDebugSizeLogging: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableDebugSizeLogging") as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableDebugSizeLogging") }
    }

    static var enableDMUnreadLogging: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableDMUnreadLogging") as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableDMUnreadLogging") }
    }

    // Reels: render cached/fast items immediately for instant first paint
    static var enableReelsInstantStart: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableReelsInstantStart") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableReelsInstantStart") }
    }

    // New Releases: Use Apple list as source and map to Spotify
    static var enableSpotifyNewReleasesViaAppleMapping: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableSpotifyNewReleasesViaAppleMapping") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableSpotifyNewReleasesViaAppleMapping") }
    }
    // Recommendations: enable server-side similar taste RPC as primary source
    static var enableSimilarTasteRecommendations: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableSimilarTasteRecommendations") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableSimilarTasteRecommendations") }
    }
}


