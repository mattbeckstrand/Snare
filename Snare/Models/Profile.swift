import Foundation

public struct NotificationSettings: Codable {
    public var likes: Bool?
    public var comments: Bool?
    public var messages: Bool?
    public var listening_activity: Bool?

    public init(likes: Bool? = nil, comments: Bool? = nil, messages: Bool? = nil, listening_activity: Bool? = nil) {
        self.likes = likes
        self.comments = comments
        self.messages = messages
        self.listening_activity = listening_activity
    }
}

public struct PrivacySettings: Codable {
    public var show_stats: Bool?
    public var show_favorites: Bool?
    public var show_listening_activity: Bool?

    public init(show_stats: Bool? = nil, show_favorites: Bool? = nil, show_listening_activity: Bool? = nil) {
        self.show_stats = show_stats
        self.show_favorites = show_favorites
        self.show_listening_activity = show_listening_activity
    }
}

public class Profile: Identifiable, Codable {
    public let id: String
    public var username: String?
    public var display_name: String?
    public var avatar_url: String?
    public var bio: String?
    public var created_at: String?
    public var theme_preference: String?
    public var notification_settings: NotificationSettings?
    public var privacy_settings: PrivacySettings?
    public var website_links: [String]?
    public var name: String?
    public var photo_url: String?
    public var provider: String?
    public var password: String?

    public enum CodingKeys: String, CodingKey {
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

    public var displayName: String? { display_name ?? name }
    public var avatarURL: String? { avatar_url ?? photo_url }
    public var favoriteGenre: String? { nil }
    public var favoriteArtist: String? { nil }
    public var favoriteAlbum: String? { nil }
    public var favoriteSong: String? { nil }

    public init(id: String, username: String?, display_name: String?, avatar_url: String?, bio: String?, created_at: String?, theme_preference: String?, notification_settings: NotificationSettings?, privacy_settings: PrivacySettings?, website_links: [String]?, name: String?, photo_url: String?, provider: String?, password: String?) {
        self.id = id
        self.username = username
        self.display_name = display_name
        self.avatar_url = avatar_url
        self.bio = bio
        self.created_at = created_at
        self.theme_preference = theme_preference
        self.notification_settings = notification_settings
        self.privacy_settings = privacy_settings
        self.website_links = website_links
        self.name = name
        self.photo_url = photo_url
        self.provider = provider
        self.password = password
    }
} 