import SwiftUI

/// Environment key for passing a matched-geometry namespace through the view hierarchy.
/// This enables hero transitions between feed cards and detail views within the same NavigationStack.
struct HeroNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    var heroNamespace: Namespace.ID? {
        get { self[HeroNamespaceKey.self] }
        set { self[HeroNamespaceKey.self] = newValue }
    }
}
