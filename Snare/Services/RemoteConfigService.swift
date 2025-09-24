import Foundation

struct AppRemoteConfig: Codable {
    struct Flag: Codable {
        let enabled: Bool
        let rollout: Int
    }
    let version: Int
    let ttlSeconds: Int
    let flags: [String: Flag]
    let params: [String: Double]
    // Optional gating fields for safety (not required by client)
    let minAppVersion: String?
    let note: String?
}

final class RemoteConfigService: ObservableObject {
    static let shared = RemoteConfigService()

    @Published private(set) var config: AppRemoteConfig?
    @Published private(set) var lastLoadSource: LoadSource? = nil

    private let cacheKey = "remote_config_cache"
    private let cacheTimeKey = "remote_config_cache_time"
    private let networkFetchTimeKey = "remote_config_network_fetch_time"

    private init() {
        self.config = readCacheIfAny()
    }

    func load(forceRefresh: Bool = false) async {
        if !forceRefresh, let fresh = readCacheIfFresh() {
            await MainActor.run {
                self.config = fresh
                self.lastLoadSource = .cacheFresh
            }
            return
        }
        guard let fetched = await fetchFromServer() else {
            if let cached = readCacheIfAny() {
                await MainActor.run {
                    self.config = cached
                    self.lastLoadSource = .cacheStale
                }
            }
            return
        }
        writeCache(fetched)
        await MainActor.run {
            self.config = fetched
            self.lastLoadSource = .network
            Analytics.shared.capture(.onboardingStepChanged, properties: [
                "event": "remote_config_loaded",
                "version": fetched.version,
                "has_flags": !fetched.flags.isEmpty,
                "has_params": !fetched.params.isEmpty
            ])
        }
    }

    /// If last successful network fetch is older than maxAge, forces a refresh; otherwise uses cached rules.
    func refreshIfStale(maxAge seconds: TimeInterval) async {
        let lastNetwork = (UserDefaults.standard.object(forKey: networkFetchTimeKey) as? Date) ?? .distantPast
        let shouldForce = Date().timeIntervalSince(lastNetwork) > seconds
        await load(forceRefresh: shouldForce)
    }

    func isEnabled(_ name: String, userStablePercentile: Int) -> Bool {
        guard let c = config, let node = c.flags[name] else { return false }
        guard (0...100).contains(node.rollout) else { return false }
        return node.enabled && userStablePercentile < node.rollout
    }

    func paramDouble(_ key: String, default defaultValue: Double) -> Double {
        guard let c = config else { return defaultValue }
        return c.params[key] ?? defaultValue
    }

    private func readCacheIfFresh() -> AppRemoteConfig? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let savedAt = UserDefaults.standard.object(forKey: cacheTimeKey) as? Date,
              let config = try? JSONDecoder().decode(AppRemoteConfig.self, from: data)
        else { return nil }
        if Date().timeIntervalSince(savedAt) < Double(config.ttlSeconds) {
            return config
        }
        return nil
    }

    private func readCacheIfAny() -> AppRemoteConfig? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey) else { return nil }
        return try? JSONDecoder().decode(AppRemoteConfig.self, from: data)
    }

    private func writeCache(_ config: AppRemoteConfig) {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: cacheKey)
            UserDefaults.standard.set(Date(), forKey: cacheTimeKey)
            UserDefaults.standard.set(Date(), forKey: networkFetchTimeKey)
        }
    }

    // MARK: - Status Accessors
    enum LoadSource: String { case network, cacheFresh, cacheStale }

    var lastNetworkFetchAt: Date? {
        return UserDefaults.standard.object(forKey: networkFetchTimeKey) as? Date
    }

    var lastCacheWriteAt: Date? {
        return UserDefaults.standard.object(forKey: cacheTimeKey) as? Date
    }

    private func fetchFromServer() async -> AppRemoteConfig? {
        // Prefer configured URL from Info.plist
        let urlString = AppConfig.shared.remoteConfigUrl.isEmpty
            ? "\(AppConfig.shared.supabaseUrl)/functions/v1/remote-config"
            : AppConfig.shared.remoteConfigUrl
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        // Optionally add API key header if your endpoint requires it
        if !AppConfig.shared.supabaseAnonKey.isEmpty {
            request.addValue(AppConfig.shared.supabaseAnonKey, forHTTPHeaderField: "apikey")
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            let decoded = try JSONDecoder().decode(AppRemoteConfig.self, from: data)
            // Basic validation
            if decoded.version <= 0 || decoded.ttlSeconds <= 0 { return nil }
            return decoded
        } catch {
            return nil
        }
    }
}

func stablePercentileForUser(userId: String) -> Int {
    var hasher = Hasher()
    hasher.combine(userId)
    let hash = hasher.finalize()
    return abs(hash % 100)
}


