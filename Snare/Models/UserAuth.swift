import Foundation

struct UserAuth: Codable, Hashable {
    let id: String
    let email: String
    let username: String?
    let createdAt: Date?
    // Add more fields as needed based on your auth response
} 