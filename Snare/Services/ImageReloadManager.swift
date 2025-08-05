import Foundation
import SwiftUI
import Kingfisher

/// A tiny global object that lets any part of the app signal “try re-loading cached images now”.
///
/// 1. `version` starts at 0 and increments with every `bump()`.
/// 2. Every view that cares can observe `version` for changes (e.g. in `KFImage`).
/// 3. `bump()` also clears Kingfisher's cache so fresh copies can be fetched.
@MainActor
final class ImageReloadManager: ObservableObject {
    static let shared = ImageReloadManager()
    @Published private(set) var version: Int = 0
    private init() {}

    /// Increment the version and clear cached images.
    func bump() {
        version += 1
        // Clear Kingfisher's cache
        KingfisherManager.shared.cache.clearMemoryCache()
        KingfisherManager.shared.cache.clearDiskCache()
    }
} 