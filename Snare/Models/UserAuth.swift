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

struct ProfileComment: Codable, Identifiable {
    let id: UUID
    let profileId: UUID
    let authorId: UUID
    let content: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, content
        case profileId = "profile_id"
        case authorId = "author_id"
        case createdAt = "created_at"
    }
}

struct ProfileCommentInsert: Encodable {
    let profile_id: String
    let author_id: String
    let content: String
}

// Review Comment Models (for commenting on user's reviews)
struct ReviewComment: Codable, Identifiable {
    let id: UUID
    let reviewId: String // This references the UserFavorite.id
    let authorId: UUID
    let content: String
    let createdAt: Date
    let parentId: UUID? // <-- Add this for threading
    let editedAt: Date? = nil
    // Optional relationship data
    var author: Profile?
    var mentionedUsers: [Profile]?

    enum CodingKeys: String, CodingKey {
        case id, content
        case reviewId = "review_id"
        case authorId = "author_id"
        case createdAt = "created_at"
        case parentId = "parent_id"
        case author
        case mentionedUsers = "mentioned_users"
        case editedAt = "edited_at"
    }
}

struct ReviewCommentInsert: Encodable {
    let review_id: String
    let author_id: String
    let content: String
    let parent_id: String? // <-- Add this for threading
}

// If needed for compatibility, add:
typealias SnareAuthResponse = AuthResponse 