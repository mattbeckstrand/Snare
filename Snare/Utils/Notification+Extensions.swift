import Foundation

extension Notification.Name {
    static let reviewDeleted = Notification.Name("ReviewDeleted")
    static let discoveryDeleted = Notification.Name("DiscoveryDeleted")
    static let repostCreated = Notification.Name("RepostCreated")
    static let reviewCreated = Notification.Name("ReviewCreated")
    static let reviewUpdated = Notification.Name("ReviewUpdated")
    static let reviewPostingStarted = Notification.Name("ReviewPostingStarted")
    static let reviewPostingFailed = Notification.Name("ReviewPostingFailed")
    static let dismissRecentPlays = Notification.Name("DismissRecentPlays")
    static let discoveryCreated = Notification.Name("DiscoveryCreated")
    static let discoveryUpdated = Notification.Name("DiscoveryUpdated")
    static let discoveryPostingStarted = Notification.Name("DiscoveryPostingStarted")
    static let discoveryPostingFailed = Notification.Name("DiscoveryPostingFailed")
    /// Posted after the current user successfully updates their profile (e.g. avatar, name, bio).
    static let userProfileUpdated = Notification.Name("userProfileUpdated")
    /// Posted when the current user follows or unfollows someone so any friend-related UIs can refresh.
    static let friendsDataChanged = Notification.Name("friendsDataChanged")
    /// Posted when review data should be refreshed (e.g. after deep link navigation)
    static let refreshReviewData = Notification.Name("refreshReviewData")
    static let followerCountsChanged = Notification.Name("followerCountsChanged")
    static let sessionRestorationFailed = Notification.Name("sessionRestorationFailed")
} 