import Foundation

class CacheService {
    static let shared = CacheService()
    private let userDefaults = UserDefaults.standard
    private let cacheVersion = "1.1" // Increment this to invalidate old cache
    private let memoryCache = NSCache<NSString, NSData>()
    private let indexKey = "__cache_index__"
    private let queue = DispatchQueue(label: "CacheService.queue")
    private let maxEntryBytes: Int = 2 * 1024 * 1024 // ~2MB safety cap
    private var logCounter: Int = 0

    private init() {
        // Reasonable defaults; adjust if needed
        memoryCache.countLimit = 256
        memoryCache.totalCostLimit = 8 * 1024 * 1024 // ~8MB decoded data
    }

    // MARK: - Key Index Management
    private func addToIndex(_ key: String) {
        var current = (userDefaults.array(forKey: indexKey) as? [String]) ?? []
        if !current.contains(key) {
            current.append(key)
            userDefaults.set(current, forKey: indexKey)
        }
    }
    private func removeFromIndex(_ key: String) {
        guard var current = (userDefaults.array(forKey: indexKey) as? [String]) else { return }
        if let idx = current.firstIndex(of: key) {
            current.remove(at: idx)
            userDefaults.set(current, forKey: indexKey)
        }
    }

    private func maybeLog(_ message: String) {
        guard PerformanceFeatures.enableCacheLogging else { return }
        logCounter &+= 1
        if logCounter % 20 == 0 { print(message) }
    }

    func save<T: Codable>(object: T, for key: String) {
        queue.async {
            do {
                let encoder = JSONEncoder()
                let data = try encoder.encode(object)
                // Skip very large entries to keep UserDefaults performant
                if data.count > self.maxEntryBytes {
                    self.maybeLog("[Cache] skip save (too large) key=\(key) size=\(data.count)")
                    return
                }
                let wrappedData = CacheWrapper(data: data, version: self.cacheVersion, timestamp: Date())
                let wrappedDataEncoded = try encoder.encode(wrappedData)
                self.userDefaults.set(wrappedDataEncoded, forKey: key)
                // Save to memory cache as well
                self.memoryCache.setObject(wrappedDataEncoded as NSData, forKey: key as NSString, cost: wrappedDataEncoded.count)
                self.addToIndex(key)
                self.maybeLog("[Cache] save key=\(key) bytes=\(wrappedDataEncoded.count)")
            } catch {
                // Remove corrupted cache entry
                self.userDefaults.removeObject(forKey: key)
                self.memoryCache.removeObject(forKey: key as NSString)
                self.removeFromIndex(key)
            }
        }
    }

    func load<T: Codable>(type: T.Type, for key: String) -> T? {
        return queue.sync {
            // Try memory cache first
            let cachedData: Data? = {
                if let mem = self.memoryCache.object(forKey: key as NSString) as Data? {
                    return mem
                }
                return self.userDefaults.data(forKey: key)
            }()
            guard let data = cachedData else { return nil }
            do {
                let decoder = JSONDecoder()
                let wrapper = try decoder.decode(CacheWrapper.self, from: data)
                // Check cache version
                guard wrapper.version == self.cacheVersion else {
                    self.remove(for: key)
                    return nil
                }
                // Check if cache is too old (increased to 4 hours for better performance)
                let age = Date().timeIntervalSince(wrapper.timestamp)
                if age > 14400 {
                    self.remove(for: key)
                    return nil
                }
                let value = try decoder.decode(type, from: wrapper.data)
                // Promote to memory if it came from disk
                if self.memoryCache.object(forKey: key as NSString) == nil {
                    self.memoryCache.setObject(data as NSData, forKey: key as NSString, cost: data.count)
                }
                self.maybeLog("[Cache] hit key=\(key) age=\(Int(age))s")
                return value
            } catch {
                // Remove corrupted cache entry
                self.remove(for: key)
                return nil
            }
        }
    }
    
    /// Load with custom TTL
    func load<T: Codable>(type: T.Type, for key: String, ttl: TimeInterval) -> T? {
        return queue.sync {
            // Try memory cache first
            let cachedData: Data? = {
                if let mem = self.memoryCache.object(forKey: key as NSString) as Data? {
                    return mem
                }
                return self.userDefaults.data(forKey: key)
            }()
            guard let data = cachedData else { return nil }
            do {
                let decoder = JSONDecoder()
                let wrapper = try decoder.decode(CacheWrapper.self, from: data)
                // Check cache version
                guard wrapper.version == self.cacheVersion else {
                    self.remove(for: key)
                    return nil
                }
                let age = Date().timeIntervalSince(wrapper.timestamp)
                // Check if cache is too old based on custom TTL
                if age > ttl {
                    self.remove(for: key)
                    return nil
                }
                let value = try decoder.decode(type, from: wrapper.data)
                // Promote to memory if it came from disk
                if self.memoryCache.object(forKey: key as NSString) == nil {
                    self.memoryCache.setObject(data as NSData, forKey: key as NSString, cost: data.count)
                }
                self.maybeLog("[Cache] hit ttl key=\(key) age=\(Int(age))s ttl=\(Int(ttl))s")
                return value
            } catch {
                // Remove corrupted cache entry
                self.remove(for: key)
                return nil
            }
        }
    }

    func remove(for key: String) {
        queue.async {
            self.userDefaults.removeObject(forKey: key)
            self.memoryCache.removeObject(forKey: key as NSString)
            self.removeFromIndex(key)
            self.maybeLog("[Cache] remove key=\(key)")
        }
    }
    
    func clearAll() {
        queue.async {
            let keys = ["profile_cache", "favorites_cache", "follower_info_cache", "current_user_profile"]
            keys.forEach { self.userDefaults.removeObject(forKey: $0) }
            // Also remove user profile caches
            let userDefaultsKeys = self.userDefaults.dictionaryRepresentation().keys
            let userProfileKeys = userDefaultsKeys.filter { $0.hasPrefix("user_profile_") }
            userProfileKeys.forEach { self.userDefaults.removeObject(forKey: $0) }
            // Clear tracked indexed keys
            if let tracked = self.userDefaults.array(forKey: self.indexKey) as? [String] {
                for key in tracked { self.userDefaults.removeObject(forKey: key) }
                self.userDefaults.removeObject(forKey: self.indexKey)
            }
            self.clearMemory()
            self.maybeLog("[Cache] clearAll")
        }
    }

    // MARK: - Advanced Invalidation
    func remove(byPrefix prefix: String) {
        queue.async {
            let allKeys = (self.userDefaults.array(forKey: self.indexKey) as? [String]) ?? Array(self.userDefaults.dictionaryRepresentation().keys)
            for key in allKeys where key.hasPrefix(prefix) {
                self.userDefaults.removeObject(forKey: key)
                self.memoryCache.removeObject(forKey: key as NSString)
                self.removeFromIndex(key)
            }
            self.maybeLog("[Cache] remove byPrefix=\(prefix)")
        }
    }

    func removeAll(containing substring: String) {
        queue.async {
            let allKeys = (self.userDefaults.array(forKey: self.indexKey) as? [String]) ?? Array(self.userDefaults.dictionaryRepresentation().keys)
            for key in allKeys where key.contains(substring) {
                self.userDefaults.removeObject(forKey: key)
                self.memoryCache.removeObject(forKey: key as NSString)
                self.removeFromIndex(key)
            }
            self.maybeLog("[Cache] remove containing=\(substring)")
        }
    }

    func clearMemory() {
        memoryCache.removeAllObjects()
    }

    /// One-time cleanup for legacy keys that used raw UserDefaults without namespacing
    func cleanupLegacyKeys() {
        let legacyKeys = [
            "cached_recently_played",
            "cached_recently_played_time",
            "cached_for_you_activity",
            "cached_for_you_activity_time"
        ]
        for key in legacyKeys { userDefaults.removeObject(forKey: key) }
        // Remove old discover_* without TTL time keys if they exist; leave valid ones intact
        let all = userDefaults.dictionaryRepresentation().keys
        for key in all where key.hasPrefix("discover_") && key.hasSuffix("_time") {
            // paired with data key
            let dataKey = String(key.dropLast(5)) // remove "_time"
            userDefaults.removeObject(forKey: key)
            userDefaults.removeObject(forKey: dataKey)
        }
    }

    // Build a per-user scoped key. Returns nil if no user available.
    @MainActor
    func userScoped(_ base: String) -> String? {
        if let uid = AuthService.shared.session?.user.id.uuidString {
            return "\(base)_\(uid)"
        }
        return nil
    }

    /// Prune index occasionally (e.g., weekly) to remove orphaned keys.
    func pruneIndexIfNeeded() {
        let lastPruneKey = "__cache_last_prune__"
        let now = Date()
        let sevenDays: TimeInterval = 7 * 24 * 60 * 60
        let last = userDefaults.object(forKey: lastPruneKey) as? Date ?? .distantPast
        guard now.timeIntervalSince(last) > sevenDays else { return }
        let allKeys = (userDefaults.array(forKey: indexKey) as? [String]) ?? []
        // Drop any keys that no longer exist in user defaults
        let existing = allKeys.filter { userDefaults.object(forKey: $0) != nil }
        userDefaults.set(existing, forKey: indexKey)
        userDefaults.set(now, forKey: lastPruneKey)
        maybeLog("[Cache] pruned index size=\(existing.count)")
    }
}

private struct CacheWrapper: Codable {
    let data: Data
    let version: String
    let timestamp: Date
} 
