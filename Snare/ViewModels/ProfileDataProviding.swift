import Foundation

/// Shared protocol for profile display data consumed by views that work
/// with both `ProfileViewModel` (current user) and `UserProfileViewModel`
/// (other users).  Refines the existing per-feature protocols so a single
/// generic constraint is sufficient.
@MainActor
protocol ProfileDataProviding: ListeningHistoryViewModelProtocol, RepliesViewModelProtocol {
    // MARK: - Core Data
    var user: Profile? { get }
    var userFavorites: [UserFavorite] { get }
    var platformConnections: [PlatformConnection] { get }
    var playlists: [Playlist] { get }
    var followers: [Profile] { get }
    var following: [Profile] { get }

    // MARK: - Counts
    var replyCount: Int { get }
    var cachedReviewCount: Int { get }
    var summaryPlaylistsCount: Int { get }
}
