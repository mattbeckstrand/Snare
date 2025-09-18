import Foundation

/// Centralized feature flags for non-performance features.
/// Use as a single source of truth to gate feature code paths.
enum FeatureFlags {
    // Contacts-based friend discovery and invites
    static var enableContactsInvite: Bool {
        get { UserDefaults.standard.object(forKey: "feature_enableContactsInvite") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "feature_enableContactsInvite") }
    }
}


