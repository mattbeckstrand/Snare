import Foundation

extension Notification.Name {
    // Listening History
    static let listeningHistoryDidChange = Notification.Name("listeningHistoryDidChange")
    static let listeningHistorySynced = Notification.Name("listeningHistorySynced")
    static let recentPlaysUpdated = Notification.Name("recentPlaysUpdated")

    // Reviews
    static let reviewPostingStarted = Notification.Name("reviewPostingStarted")
    static let reviewCreated = Notification.Name("reviewCreated")
    static let reviewUpdated = Notification.Name("reviewUpdated")
    static let reviewPostingFailed = Notification.Name("reviewPostingFailed")
    static let reviewDeleted = Notification.Name("reviewDeleted")

    // Discoveries
    static let discoveryPostingStarted = Notification.Name("discoveryPostingStarted")
    static let discoveryCreated = Notification.Name("discoveryCreated")
    static let discoveryUpdated = Notification.Name("discoveryUpdated")
    static let discoveryPostingFailed = Notification.Name("discoveryPostingFailed")
    static let discoveryDeleted = Notification.Name("discoveryDeleted")
    
    // Social & User
    static let friendsDataChanged = Notification.Name("friendsDataChanged")
    static let userProfileUpdated = Notification.Name("userProfileUpdated")
    static let followerCountsChanged = Notification.Name("followerCountsChanged")
    static let followingUsersUpdated = Notification.Name("followingUsersUpdated")
    static let followRequestsChanged = Notification.Name("followRequestsChanged")
    static let followingActivityUpdated = Notification.Name("followingActivityUpdated")
    static let repostCreated = Notification.Name("repostCreated")
    static let repostDeleted = Notification.Name("repostDeleted")

    // Comments
    static let CommentAdded = Notification.Name("CommentAdded")
    static let CommentDeleted = Notification.Name("CommentDeleted")
    static let CommentUpdated = Notification.Name("CommentUpdated")
    static let DiscoveryCommentAdded = Notification.Name("DiscoveryCommentAdded")
    static let DiscoveryCommentDeleted = Notification.Name("DiscoveryCommentDeleted")

    // Auth & Onboarding
    static let sessionRestorationFailed = Notification.Name("sessionRestorationFailed")
    static let preAuthOnboardingCompleted = Notification.Name("preAuthOnboardingCompleted")
    static let onboardingCompleted = Notification.Name("onboardingCompleted")

    // Playlists
    static let PlaylistsUpdated = Notification.Name("PlaylistsUpdated")
    static let ScenariosUpdated = Notification.Name("ScenariosUpdated")

    // UI Navigation & State
    static let dismissRecentPlays = Notification.Name("dismissRecentPlays")
    static let SwitchToTab = Notification.Name("SwitchToTab")
    static let ShowNotifications = Notification.Name("ShowNotifications")
    static let ClearReviewState = Notification.Name("ClearReviewState")
    static let ScrollToComment = Notification.Name("ScrollToComment")
    static let dismissSongSelection = Notification.Name("dismissSongSelection")
    static let ScrollToBottomComment = Notification.Name("ScrollToBottomComment")
    static let NavigateToProfile = Notification.Name("NavigateToProfile")
    static let TabReselected = Notification.Name("TabReselected")
    static let HomeTabReselected = Notification.Name("HomeTabReselected")
}
