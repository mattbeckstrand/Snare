import Foundation

// MARK: - Network Statistics Model
struct NetworkStatistics: Codable {
    let totalUsers: Int
    let followingCount: Int
    let availableCount: Int
    let networkDensity: Double
}
