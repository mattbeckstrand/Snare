import Foundation

class CacheService {
    static let shared = CacheService()
    private let userDefaults = UserDefaults.standard

    private init() {}

    func save<T: Codable>(object: T, for key: String) {
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(object)
            userDefaults.set(data, forKey: key)
        } catch {
            print("Error saving to cache: \(error)")
        }
    }

    func load<T: Codable>(type: T.Type, for key: String) -> T? {
        guard let data = userDefaults.data(forKey: key) else { return nil }
        do {
            let decoder = JSONDecoder()
            return try decoder.decode(type, from: data)
        } catch {
            print("Error loading from cache: \(error)")
            return nil
        }
    }

    func remove(for key: String) {
        userDefaults.removeObject(forKey: key)
    }
} 