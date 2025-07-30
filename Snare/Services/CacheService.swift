import Foundation

class CacheService {
    static let shared = CacheService()
    private let userDefaults = UserDefaults.standard
    private let cacheVersion = "1.1" // Increment this to invalidate old cache

    private init() {}

    func save<T: Codable>(object: T, for key: String) {
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(object)
            let wrappedData = CacheWrapper(data: data, version: cacheVersion, timestamp: Date())
            let wrappedDataEncoded = try encoder.encode(wrappedData)
            userDefaults.set(wrappedDataEncoded, forKey: key)
        } catch {
            // Remove corrupted cache entry
            userDefaults.removeObject(forKey: key)
        }
    }

    func load<T: Codable>(type: T.Type, for key: String) -> T? {
        guard let data = userDefaults.data(forKey: key) else { return nil }
        
        do {
            let decoder = JSONDecoder()
            let wrapper = try decoder.decode(CacheWrapper.self, from: data)
            
            // Check cache version
            guard wrapper.version == cacheVersion else {
                remove(for: key)
                return nil
            }
            
            // Check if cache is too old (increased to 4 hours for better performance)
            if Date().timeIntervalSince(wrapper.timestamp) > 14400 {
                remove(for: key)
                return nil
            }
            
            return try decoder.decode(type, from: wrapper.data)
        } catch {
            // Remove corrupted cache entry
            remove(for: key)
            return nil
        }
    }
    
    /// Load with custom TTL
    func load<T: Codable>(type: T.Type, for key: String, ttl: TimeInterval) -> T? {
        guard let data = userDefaults.data(forKey: key) else { return nil }
        
        do {
            let decoder = JSONDecoder()
            let wrapper = try decoder.decode(CacheWrapper.self, from: data)
            
            // Check cache version
            guard wrapper.version == cacheVersion else {
                remove(for: key)
                return nil
            }
            
            // Check if cache is too old based on custom TTL
            if Date().timeIntervalSince(wrapper.timestamp) > ttl {
                remove(for: key)
                return nil
            }
            
            return try decoder.decode(type, from: wrapper.data)
        } catch {
            // Remove corrupted cache entry
            remove(for: key)
            return nil
        }
    }

    func remove(for key: String) {
        userDefaults.removeObject(forKey: key)
    }
    
    func clearAll() {
        let keys = ["profile_cache", "favorites_cache", "follower_info_cache", "current_user_profile"]
        keys.forEach { remove(for: $0) }
        
        // Also remove user profile caches
        let userDefaultsKeys = userDefaults.dictionaryRepresentation().keys
        let userProfileKeys = userDefaultsKeys.filter { $0.hasPrefix("user_profile_") }
        userProfileKeys.forEach { remove(for: $0) }
    }
}

private struct CacheWrapper: Codable {
    let data: Data
    let version: String
    let timestamp: Date
} 