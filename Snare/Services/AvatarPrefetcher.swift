import Foundation
import UIKit
import Kingfisher

/// Prefetch top-N avatars with stable cache keys and limited concurrency.
@MainActor
final class AvatarPrefetcher: ObservableObject {
    static let shared = AvatarPrefetcher()
    private init() {}

    private let cache = KingfisherManager.shared.cache
    private let downloader = KingfisherManager.shared.downloader

    // Limit concurrent prefetches to avoid network saturation and to keep slots free for visible images.
    private let maxConcurrentPrefetches = 2
    private var inFlight: Set<String> = [] // userId keys
    private var queued: [String] = []
    private var cancellables: [String: DownloadTask] = [:]

    func prefetchFirst(users: [Profile], count: Int = 8) {
        guard PerformanceFeatures.enableAvatarPrefetch else { return }
        let subset = Array(users.prefix(count))
        schedulePrefetch(for: subset)
    }

    func cancelAll() {
        for (_, task) in cancellables { task.cancel() }
        cancellables.removeAll()
        inFlight.removeAll()
        queued.removeAll()
    }

    private func schedulePrefetch(for users: [Profile]) {
        // Enqueue unique userIds
        for user in users {
            guard !user.id.isEmpty else { continue }
            if !queued.contains(user.id) && !inFlight.contains(user.id) {
                queued.append(user.id)
            }
        }
        #if DEBUG
        print("PERF Prefetch schedule: queued=\(queued.count) in_flight=\(inFlight.count)")
        #endif
        drainQueue(users: users)
    }

    private func canonicalCacheKey(for userId: String) -> String {
        return "avatar:user:\(userId)"
    }

    private func drainQueue(users: [Profile]) {
        guard !queued.isEmpty else { return }
        while inFlight.count < maxConcurrentPrefetches, let userId = queued.first {
            queued.removeFirst()
            inFlight.insert(userId)
            guard let profile = users.first(where: { $0.id == userId }), let urlString = profile.avatar_url, !urlString.isEmpty, let url = URL(string: urlString) else {
                inFlight.remove(userId)
                continue
            }

            let stableKey = canonicalCacheKey(for: userId)

            // If we already have it on disk or memory under stable key, skip network
            cache.retrieveImage(forKey: stableKey) { [weak self] result in
                guard let self = self else { return }
                switch result {
                case .success(let value) where value.image != nil:
                    #if DEBUG
                    print("PERF Prefetch hit: user=\(userId) key=\(stableKey) (memory/disk)")
                    #endif
                    Task { @MainActor in
                        self.inFlight.remove(userId)
                        self.drainQueue(users: users)
                    }
                default:
                    // Otherwise prefetch with background priority, then store under both keys (stable and URL)
                    #if DEBUG
                    let host = url.host ?? "(unknown)"
                    Task { @MainActor in
                        let q = self.queued.count
                        let f = self.inFlight.count + 1
                        print("PERF Prefetch start: user=\(userId) host=\(host) priority=0.1 queued=\(q) in_flight=\(f)")
                    }
                    #endif
                    let task = self.downloader.downloadImage(
                        with: url,
                        options: [
                            .backgroundDecode,
                            .downloadPriority(0.1)
                        ]
                    ) { result in
                        Task { @MainActor in
                            self.inFlight.remove(userId)
                            switch result {
                            case .success(let imageResult):
                                let image = imageResult.image
                                self.cache.store(image, forKey: stableKey)
                                self.cache.store(image, forKey: url.absoluteString)
                                #if DEBUG
                                let host = url.host ?? "(unknown)"
                                Task { @MainActor in
                                    let q = self.queued.count
                                    let f = self.inFlight.count
                                    print("PERF Prefetch done: user=\(userId) host=\(host) queued=\(q) in_flight=\(f)")
                                }
                                #endif
                            case .failure:
                                #if DEBUG
                                let host = url.host ?? "(unknown)"
                                Task { @MainActor in
                                    let q = self.queued.count
                                    let f = self.inFlight.count
                                    print("PERF Prefetch fail: user=\(userId) host=\(host) queued=\(q) in_flight=\(f)")
                                }
                                #endif
                                break
                            }
                            self.cancellables.removeValue(forKey: userId)
                            self.drainQueue(users: users)
                        }
                    }
                    Task { @MainActor in
                        self.cancellables[userId] = task
                    }
                }
            }
        }
    }
}


