import Foundation

struct UserAuth: Codable, Hashable {
    let id: String
    let email: String
    let username: String?
    let createdAt: Date?
    // Add more fields as needed based on your auth response
}

enum AuthError: Error {
    case signUpFailed(String)
    case signInFailed(String)
    case notAuthenticated
    case profileNotFound
    // Add more cases as needed
}

/// AuthResponse for SupabaseService authentication methods
struct AuthResponse: Codable {
    let session: UserAuth?
    let error: String?
}

// If needed for compatibility, add:
typealias SnareAuthResponse = AuthResponse 