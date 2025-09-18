import Foundation
import PostHog

@MainActor
enum AnalyticsEvent: String {
    case onboardingCompleted = "onboarding_completed"
    case onboardingStepChanged = "onboarding_step_changed"
    case reviewCreated = "review_created"
    case connectPlatform = "connect_platform"
    case dmSent = "dm_sent"
    case songShared = "song_shared"
    case profileViewed = "profile_viewed"
    case searchPerformed = "search_performed"
    case songPlayed = "song_played"
    case userFollowed = "user_followed"
    case commentPosted = "comment_posted"
    case reviewLiked = "review_liked"
    // Invites only (contacts sync removed)
    case contactsInviteOpened = "contacts_invite_opened"
}

@MainActor
final class Analytics {
    static let shared = Analytics()
    private init() {}
    
    func capture(_ event: AnalyticsEvent, properties: [String: Any]? = nil) {
        PostHogSDK.shared.capture(event.rawValue, properties: properties ?? [:])
    }
}


