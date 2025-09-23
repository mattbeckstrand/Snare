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
}


