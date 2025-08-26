import Foundation

/// Centralized feature flags for performance experiments.
/// Toggle at runtime by editing defaults, or flip the defaults here.
@MainActor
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

    // Artwork pipeline
    static var enableArtworkDualCacheKeys: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableArtworkDualCacheKeys") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableArtworkDualCacheKeys") }
    }

    static var enableItunesLookupThrottle: Bool {
        get { UserDefaults.standard.object(forKey: "perf_enableItunesLookupThrottle") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "perf_enableItunesLookupThrottle") }
    }
}


