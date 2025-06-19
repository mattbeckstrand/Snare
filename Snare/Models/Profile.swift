import Foundation

struct NotificationSettings: Codable {
    var likes: Bool?
    var comments: Bool?
    var messages: Bool?
    var listening_activity: Bool?
}

struct PrivacySettings: Codable {
    var show_stats: Bool?
    var show_favorites: Bool?
    var show_listening_activity: Bool?
}

struct Profile: Identifiable, Codable {
    let id: String
    var username: String?
    var display_name: String?
    var avatar_url: String?
    var bio: String?
    var created_at: String?
    var theme_preference: String?
    var notification_settings: NotificationSettings?
    var privacy_settings: PrivacySettings?
    var website_links: [String]?
    var name: String?
    var photo_url: String?
    var provider: String?
    var password: String?

    enum CodingKeys: String, CodingKey {
        case id
        case username
        case display_name
        case avatar_url
        case bio
        case created_at
        case theme_preference
        case notification_settings
        case privacy_settings
        case website_links
        case name
        case photo_url
        case provider
        case password
    }

    var displayName: String? { display_name ?? name }
    var avatarURL: String? { avatar_url ?? photo_url }
    var favoriteGenre: String? { nil }
    var favoriteArtist: String? { nil }
    var favoriteAlbum: String? { nil }
    var favoriteSong: String? { nil }
} 