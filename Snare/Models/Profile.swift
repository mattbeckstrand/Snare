import Foundation

struct NotificationSettings: Codable {
    var pushEnabled: Bool
    var emailEnabled: Bool
    var activityDigest: Bool
    
    enum CodingKeys: String, CodingKey {
        case pushEnabled = "push_enabled"
        case emailEnabled = "email_enabled"
        case activityDigest = "activity_digest"
    }
}

struct PrivacySettings: Codable {
    var profileVisibility: String // "public" or "private"
    var showListeningActivity: Bool
    var showFavorites: Bool
    
    enum CodingKeys: String, CodingKey {
        case profileVisibility = "profile_visibility"
        case showListeningActivity = "show_listening_activity"
        case showFavorites = "show_favorites"
    }
}

struct Profile: Identifiable, Codable {
    let id: UUID
    var username: String
    var displayName: String?
    var avatarUrl: String?
    var bio: String?
    var themePreference: String?
    var notificationSettings: NotificationSettings?
    var privacySettings: PrivacySettings?
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case username
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
        case bio
        case themePreference = "theme_preference"
        case notificationSettings = "notification_settings"
        case privacySettings = "privacy_settings"
        case createdAt = "created_at"
    }
} 