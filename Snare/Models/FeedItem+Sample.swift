import Foundation

extension FeedItem {
    /// Returns true if the feed item is one of the hard-coded Snare sample posts.
    var isSample: Bool {
        switch self {
        case .review(let fav, _):
            return fav.userId == SampleContent.sampleUserId
        case .discovery(let disc, _):
            return disc.userId == SampleContent.sampleUserId
        case .listening, .repost:
            return false
        }
    }
}