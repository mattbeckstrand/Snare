import Foundation

/// Centralized feature flags for non-performance features.
/// Use as a single source of truth to gate feature code paths.
enum FeatureFlags {
    // Contacts-based friend discovery and invites
    static var enableContactsInvite: Bool {
        get { UserDefaults.standard.object(forKey: "feature_enableContactsInvite") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "feature_enableContactsInvite") }
    }

    // Home feed avatar carousel visibility
    // Set to false to hide the avatar carousel on Home; true to show it
    static var enableHomeAvatarCarousel: Bool {
        get { UserDefaults.standard.object(forKey: "feature_enableHomeAvatarCarousel") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "feature_enableHomeAvatarCarousel") }
    }

    // Scenario Results mock mode (artwork-centric grid + dummy data)
    static var enableMockScenarioResults: Bool {
        get { UserDefaults.standard.object(forKey: "feature_enableMockScenarioResults") as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: "feature_enableMockScenarioResults") }
    }

    // Atomic profile summary counts (tabs render immediately with cached snapshot)
    static var enableProfileSummary: Bool {
        get { UserDefaults.standard.object(forKey: "feature_enableProfileSummary") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "feature_enableProfileSummary") }
    }

    // MARK: - Remote-backed gateway
    enum Name: String {
        case newRecommendationsV2 = "NEW_RECOMMENDATIONS_V2"
        case disableMentions = "DISABLE_MENTIONS"
    }

    static func isEnabled(_ flag: Name, userId: String?) -> Bool {
        guard let userId = userId else { return false }
        let p = stablePercentileForUser(userId: userId)
        return RemoteConfigService.shared.isEnabled(flag.rawValue, userStablePercentile: p)
    }

    static func paramDouble(_ key: String, default defaultValue: Double) -> Double {
        return RemoteConfigService.shared.paramDouble(key, default: defaultValue)
    }
}


