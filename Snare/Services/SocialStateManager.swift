import Foundation
import Combine

/// Centralized manager for social state synchronization between detail views and feed cards
@MainActor
class SocialStateManager: ObservableObject {
    static let shared = SocialStateManager()
    
    // Published properties for each content type and ID
    @Published private var reviewStates: [String: SocialState] = [:]
    @Published private var discoveryStates: [String: SocialState] = [:]
    @Published private var commentStates: [String: SocialState] = [:]
    
    // Comment count tracking for nested comments
    @Published private var commentCounts: [String: Int] = [:]
    
    private init() {}
    
    // MARK: - Social State Structure
    struct SocialState: Equatable {
        var isLiked: Bool
        var likeCount: Int
        var isReposted: Bool
        var repostCount: Int
        var commentCount: Int
        
        init(isLiked: Bool = false, likeCount: Int = 0, isReposted: Bool = false, repostCount: Int = 0, commentCount: Int = 0) {
            self.isLiked = isLiked
            self.likeCount = likeCount
            self.isReposted = isReposted
            self.repostCount = repostCount
            self.commentCount = commentCount
        }
    }
    
    // MARK: - Review State Management
    func getReviewState(for reviewId: String) -> SocialState {
        return reviewStates[reviewId] ?? SocialState()
    }
    
    func updateReviewState(for reviewId: String, state: SocialState) {
        reviewStates[reviewId] = state
    }
    
    func updateReviewLikeState(for reviewId: String, isLiked: Bool, likeCount: Int) {
        var currentState = getReviewState(for: reviewId)
        currentState.isLiked = isLiked
        currentState.likeCount = likeCount
        updateReviewState(for: reviewId, state: currentState)
    }
    
    func updateReviewRepostState(for reviewId: String, isReposted: Bool, repostCount: Int) {
        var currentState = getReviewState(for: reviewId)
        currentState.isReposted = isReposted
        currentState.repostCount = repostCount
        updateReviewState(for: reviewId, state: currentState)
    }
    
    func updateReviewCommentCount(for reviewId: String, commentCount: Int) {
        var currentState = getReviewState(for: reviewId)
        currentState.commentCount = commentCount
        updateReviewState(for: reviewId, state: currentState)
    }
    
    // MARK: - Discovery State Management
    func getDiscoveryState(for discoveryId: String) -> SocialState {
        return discoveryStates[discoveryId] ?? SocialState()
    }
    
    func updateDiscoveryState(for discoveryId: String, state: SocialState) {
        discoveryStates[discoveryId] = state
    }
    
    func updateDiscoveryLikeState(for discoveryId: String, isLiked: Bool, likeCount: Int) {
        var currentState = getDiscoveryState(for: discoveryId)
        currentState.isLiked = isLiked
        currentState.likeCount = likeCount
        updateDiscoveryState(for: discoveryId, state: currentState)
    }
    
    func updateDiscoveryRepostState(for discoveryId: String, isReposted: Bool, repostCount: Int) {
        var currentState = getDiscoveryState(for: discoveryId)
        currentState.isReposted = isReposted
        currentState.repostCount = repostCount
        updateDiscoveryState(for: discoveryId, state: currentState)
    }
    
    func updateDiscoveryCommentCount(for discoveryId: String, commentCount: Int) {
        var currentState = getDiscoveryState(for: discoveryId)
        currentState.commentCount = commentCount
        updateDiscoveryState(for: discoveryId, state: currentState)
    }
    
    // MARK: - Comment State Management
    func getCommentState(for commentId: String) -> SocialState {
        return commentStates[commentId] ?? SocialState()
    }
    
    func updateCommentState(for commentId: String, state: SocialState) {
        commentStates[commentId] = state
    }
    
    func updateCommentLikeState(for commentId: String, isLiked: Bool, likeCount: Int) {
        var currentState = getCommentState(for: commentId)
        currentState.isLiked = isLiked
        currentState.likeCount = likeCount
        updateCommentState(for: commentId, state: currentState)
    }
    
    // MARK: - Comment Count Management for Nested Comments
    func getCommentCount(for commentId: String) -> Int {
        return commentCounts[commentId] ?? 0
    }
    
    func updateCommentCount(for commentId: String, count: Int) {
        commentCounts[commentId] = count
    }
    
    // MARK: - State Observers
    func reviewStatePublisher(for reviewId: String) -> AnyPublisher<SocialState, Never> {
        return $reviewStates
            .map { states in states[reviewId] ?? SocialState() }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }
    
    func discoveryStatePublisher(for discoveryId: String) -> AnyPublisher<SocialState, Never> {
        return $discoveryStates
            .map { states in states[discoveryId] ?? SocialState() }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }
    
    func commentStatePublisher(for commentId: String) -> AnyPublisher<SocialState, Never> {
        return $commentStates
            .map { states in states[commentId] ?? SocialState() }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }
    
    func commentCountPublisher(for commentId: String) -> AnyPublisher<Int, Never> {
        return $commentCounts
            .map { counts in counts[commentId] ?? 0 }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }
    
    // MARK: - Cache Management
    func clearCache() {
        reviewStates.removeAll()
        discoveryStates.removeAll()
        commentStates.removeAll()
        commentCounts.removeAll()
    }
    
    func removeReviewState(for reviewId: String) {
        reviewStates.removeValue(forKey: reviewId)
    }
    
    func removeDiscoveryState(for discoveryId: String) {
        discoveryStates.removeValue(forKey: discoveryId)
    }
    
    func removeCommentState(for commentId: String) {
        commentStates.removeValue(forKey: commentId)
        commentCounts.removeValue(forKey: commentId)
    }
} 