import Foundation
import SwiftUI

/// A tiny global object that lets any part of the app signal “try re-loading cached images now”.
///
/// 1. `version` starts at 0 and increments with every `bump()`.
/// 2. Every view that cares can observe `version` for changes (e.g. in `CachedAsyncImage`).
/// 3. `bump()` also clears the in-memory `ImageCacheService` so fresh copies can be fetched.
@MainActor
final class ImageReloadManager: ObservableObject {
    static let shared = ImageReloadManager()
    @Published private(set) var version: Int = 0
    private init() {}

    /// Increment the version and clear cached images.
    func bump() {
        version += 1
        ImageCacheService.shared.clearCache()
        print("🔄 ImageReloadManager bump → version \(version)")
    }
} 