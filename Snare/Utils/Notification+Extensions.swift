import Foundation

extension Notification.Name {
    static let reviewDeleted = Notification.Name("ReviewDeleted")
    static let discoveryDeleted = Notification.Name("DiscoveryDeleted")
    static let repostCreated = Notification.Name("RepostCreated")
    /// Posted after the current user successfully updates their profile (e.g. avatar, name, bio).
    static let userProfileUpdated = Notification.Name("userProfileUpdated")
    /// Posted when the current user follows or unfollows someone so any friend-related UIs can refresh.
    static let friendsDataChanged = Notification.Name("friendsDataChanged")
    /// Posted when review data should be refreshed (e.g. after deep link navigation)
    static let refreshReviewData = Notification.Name("refreshReviewData")
    /// Posted to dismiss all currently presented sheets before deep link navigation
    static let dismissAllSheets = Notification.Name("dismissAllSheets")
} 