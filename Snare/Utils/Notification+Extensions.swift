import Foundation

extension Notification.Name {
    // Auth related
    static let sessionRestorationFailed = Notification.Name("sessionRestorationFailed")
    
    // User and profile related
    /// Posted after the current user successfully updates their profile (e.g. avatar, name, bio).
    static let userProfileUpdated = Notification.Name("userProfileUpdated")
    static let followerCountsChanged = Notification.Name("followerCountsChanged")
    /// Posted when follow requests change (e.g. after accepting/declining or when privacy settings change)
    static let followRequestsChanged = Notification.Name("followRequestsChanged")
    /// Posted when the current user follows or unfollows someone so any friend-related UIs can refresh.
    static let friendsDataChanged = Notification.Name("friendsDataChanged")
    
    // Review related
    static let reviewPostingStarted = Notification.Name("ReviewPostingStarted")
    static let reviewCreated = Notification.Name("ReviewCreated")
    static let reviewUpdated = Notification.Name("ReviewUpdated")
    static let reviewPostingFailed = Notification.Name("ReviewPostingFailed")
    static let reviewDeleted = Notification.Name("ReviewDeleted")
    /// Posted when review data should be refreshed (e.g. after deep link navigation)
    static let refreshReviewData = Notification.Name("refreshReviewData")
    
    // Discovery related
    static let discoveryPostingStarted = Notification.Name("DiscoveryPostingStarted")
    static let discoveryCreated = Notification.Name("DiscoveryCreated")
    static let discoveryUpdated = Notification.Name("DiscoveryUpdated")
    static let discoveryPostingFailed = Notification.Name("DiscoveryPostingFailed")
    static let discoveryDeleted = Notification.Name("DiscoveryDeleted")
    
    // UI related
    static let dismissRecentPlays = Notification.Name("DismissRecentPlays")
    /// Posted to dismiss all currently presented sheets before deep link navigation
    static let dismissAllSheets = Notification.Name("dismissAllSheets")
    
    // Repost related
    static let repostCreated = Notification.Name("RepostCreated")
    
    // Listening history related
    static let listeningHistorySynced = Notification.Name("listeningHistorySynced")
    /// Posted when recent plays data is updated centrally
    static let recentPlaysUpdated = Notification.Name("recentPlaysUpdated")
    
    // Home view related
    static let followingUsersUpdated = Notification.Name("followingUsersUpdated")
    
    // Comment related
    static let didPostNewComment = Notification.Name("didPostNewComment")
}
