import Foundation

public struct FollowerCountWrapper: Codable, Equatable {
    public let count: Int
}

public struct NotificationSettings: Codable {
    public var push_notifications_enabled: Bool?
    public var likes: Bool?
    public var comments: Bool?
    public var messages: Bool?
    public var listening_activity: Bool?
    public var follows: Bool?
    public var reposts: Bool?
    public var mentions: Bool?

    public init(push_notifications_enabled: Bool? = nil, likes: Bool? = nil, comments: Bool? = nil, messages: Bool? = nil, listening_activity: Bool? = nil, follows: Bool? = nil, reposts: Bool? = nil, mentions: Bool? = nil) {
        self.push_notifications_enabled = push_notifications_enabled
        self.likes = likes
        self.comments = comments
        self.messages = messages
        self.listening_activity = listening_activity
        self.follows = follows
        self.reposts = reposts
        self.mentions = mentions
    }
}

public struct PrivacySettings: Codable {
    public var show_stats: Bool?
    public var show_favorites: Bool?
    public var show_listening_activity: Bool?
    public var is_private_account: Bool?
    public var show_in_discovery: Bool?
    public var allow_follow_requests: Bool?
    public var allow_messages_from_everyone: Bool?
    public var share_listening_stats: Bool?

    public init(
        show_stats: Bool? = nil,
        show_favorites: Bool? = nil,
        show_listening_activity: Bool? = nil,
        is_private_account: Bool? = nil,
        show_in_discovery: Bool? = nil,
        allow_follow_requests: Bool? = nil,
        allow_messages_from_everyone: Bool? = nil,
        share_listening_stats: Bool? = nil
    ) {
        self.show_stats = show_stats
        self.show_favorites = show_favorites
        self.show_listening_activity = show_listening_activity
        self.is_private_account = is_private_account
        self.show_in_discovery = show_in_discovery
        self.allow_follow_requests = allow_follow_requests
        self.allow_messages_from_everyone = allow_messages_from_everyone
        self.share_listening_stats = share_listening_stats
    }
}

public struct Profile: Identifiable, Codable, Equatable, Hashable {
    public let id: String
    public var username: String?
    public var first_name: String?
    public var last_name: String?
    public var display_name: String? // legacy fallback
    public var avatar_url: String?
    public var bio: String?
    public var created_at: String?
    public var theme_preference: String?
    public var notification_settings: NotificationSettings?
    public var privacy_settings: PrivacySettings?
    public var website_links: [String]?
    public var name: String?
    public var provider: String?
    public var password: String?
    public var onboarding_completed: Bool?
    public var onboarding_step: String?
    public var first_review_completed: Bool?
    public var is_active: Bool?
    public var tastemaker: Bool?
    public var is_admin: Bool?
    // NEW: Suspension fields
    public var suspended_until: String?
    public var suspension_reason: String?
    public var suspension_count: Int?
    // NEW: Music platform preference
    public var primary_music_platform: String?
    
    private var follower_count: [FollowerCountWrapper]?

    public var followerCount: Int? {
        follower_count?.first?.count
    }
    
    // NEW: Computed property to check if user is currently suspended
    public var isSuspended: Bool {
        guard let suspendedUntil = suspended_until else { return false }
        let formatter = ISO8601DateFormatter()
        guard let suspensionDate = formatter.date(from: suspendedUntil) else { return false }
        return suspensionDate > Date()
    }
    
    // NEW: Computed property to get suspension status
    public var suspensionStatus: String {
        if isSuspended {
            guard let suspendedUntil = suspended_until else { return "Suspended" }
            let formatter = ISO8601DateFormatter()
            guard let suspensionDate = formatter.date(from: suspendedUntil) else { return "Suspended" }
            
            let timeRemaining = suspensionDate.timeIntervalSince(Date())
            if timeRemaining > 24 * 60 * 60 {
                let days = Int(timeRemaining / (24 * 60 * 60))
                return "Suspended for \(days) more day\(days == 1 ? "" : "s")"
            } else if timeRemaining > 60 * 60 {
                let hours = Int(timeRemaining / (60 * 60))
                return "Suspended for \(hours) more hour\(hours == 1 ? "" : "s")"
            } else {
                let minutes = Int(timeRemaining / 60)
                return "Suspended for \(minutes) more minute\(minutes == 1 ? "" : "s")"
            }
        } else if suspended_until != nil {
            return "Suspension expired"
        } else {
            return "Active"
        }
    }

    public static func == (lhs: Profile, rhs: Profile) -> Bool {
        lhs.id == rhs.id &&
        lhs.username == rhs.username &&
        lhs.display_name == rhs.display_name &&
        lhs.avatar_url == rhs.avatar_url &&
        lhs.bio == rhs.bio &&
        lhs.tastemaker == rhs.tastemaker &&
        lhs.is_admin == rhs.is_admin
    }
    
    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(username)
        hasher.combine(display_name)
        hasher.combine(avatar_url)
        hasher.combine(bio)
        hasher.combine(tastemaker)
        hasher.combine(is_admin)
    }

    public enum CodingKeys: String, CodingKey {
        case id
        case username
        case first_name
        case last_name
        case display_name
        case avatar_url
        case bio
        case created_at
        case theme_preference
        case notification_settings
        case privacy_settings
        case website_links
        case name
        case provider
        case password
        case onboarding_completed
        case onboarding_step
        case first_review_completed
        case is_active
        case tastemaker
        case is_admin
        case follower_count
        case suspended_until
        case suspension_reason
        case suspension_count
        case primary_music_platform
    }

    public var displayName: String? {
        // Prefer persisted display_name; fall back to legacy first/last only if needed
        if let dn = display_name, !dn.isEmpty {
            return dn
        }
        if let first = first_name, !first.isEmpty {
            return ("\(first) \(last_name ?? "")").trimmingCharacters(in: .whitespaces)
        }
        return name
    }
    public var avatarURL: String? { avatar_url }
    public var favoriteGenre: String? { nil }
    public var favoriteArtist: String? { nil }
    public var favoriteAlbum: String? { nil }
    public var favoriteSong: String? { nil }

    public init(id: String, username: String?, first_name: String?, last_name: String?, avatar_url: String?, bio: String?, created_at: String?, theme_preference: String?, notification_settings: NotificationSettings?, privacy_settings: PrivacySettings?, website_links: [String]?, name: String?, provider: String?, password: String?, onboarding_completed: Bool? = false, onboarding_step: String? = nil, first_review_completed: Bool? = false, is_active: Bool? = true, tastemaker: Bool? = false, is_admin: Bool? = false, suspended_until: String? = nil, suspension_reason: String? = nil, suspension_count: Int? = 0, primary_music_platform: String? = nil) {
        self.id = id
        self.username = username
        self.first_name = first_name
        self.last_name = last_name
        self.avatar_url = avatar_url
        self.bio = bio
        self.created_at = created_at
        self.theme_preference = theme_preference
        self.notification_settings = notification_settings
        self.privacy_settings = privacy_settings
        self.website_links = website_links
        self.name = name
        self.provider = provider
        self.password = password
        self.onboarding_completed = onboarding_completed
        self.onboarding_step = onboarding_step
        self.first_review_completed = first_review_completed
        self.is_active = is_active
        self.tastemaker = tastemaker
        self.is_admin = is_admin
        self.suspended_until = suspended_until
        self.suspension_reason = suspension_reason
        self.suspension_count = suspension_count
        self.primary_music_platform = primary_music_platform
    }

    // Legacy initializer keeping display_name for existing call sites
    public init(id: String, username: String?, display_name: String?, avatar_url: String?, bio: String?, created_at: String?, theme_preference: String?, notification_settings: NotificationSettings?, privacy_settings: PrivacySettings?, website_links: [String]?, name: String?, provider: String?, password: String?, onboarding_completed: Bool? = false, first_review_completed: Bool? = false, is_active: Bool? = true, tastemaker: Bool? = false) {
        self.init(id: id, username: username, first_name: display_name, last_name: nil, avatar_url: avatar_url, bio: bio, created_at: created_at, theme_preference: theme_preference, notification_settings: notification_settings, privacy_settings: privacy_settings, website_links: website_links, name: name, provider: provider, password: password, onboarding_completed: onboarding_completed, first_review_completed: first_review_completed, is_active: is_active, tastemaker: tastemaker)
        self.display_name = display_name
    }
} 
