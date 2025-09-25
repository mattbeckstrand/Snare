import SwiftUI
import Foundation

// MARK: - Replies ViewModel Protocol
// Allows RepliesView to work with both ProfileViewModel and UserProfileViewModel
protocol RepliesViewModelProtocol: ObservableObject {
    var user: Profile? { get }
    func fetchReview(byId reviewId: String) async -> UserFavorite?
}

// MARK: - Replies Navigation State
enum RepliesNavigationState: Identifiable, Equatable {
    case review(String) // reviewId
    case discovery(String) // discoveryId
    case comment(UUID, TwitterCommentRow.ParentType) // commentId, parentType
    
    var id: String {
        switch self {
        case .review(let reviewId): return "review-\(reviewId)"
        case .discovery(let discoveryId): return "discovery-\(discoveryId)"
        case .comment(let commentId, let parentType): return "comment-\(commentId)-\(parentType)"
        }
    }
    
    static func == (lhs: RepliesNavigationState, rhs: RepliesNavigationState) -> Bool {
        switch (lhs, rhs) {
        case (.review(let lhsId), .review(let rhsId)):
            return lhsId == rhsId
        case (.discovery(let lhsId), .discovery(let rhsId)):
            return lhsId == rhsId
        case (.comment(let lhsId, let lhsParent), .comment(let rhsId, let rhsParent)):
            return lhsId == rhsId && lhsParent == rhsParent
        default:
            return false
        }
    }
}

struct RepliesView<VM: RepliesViewModelProtocol>: View {
    @ObservedObject var viewModel: VM
    let searchText: String
    @Binding var navigationState: RepliesNavigationState?
    @Binding var selectedReviewForDetail: UserFavorite?
    @Binding var activeDiscoveryForDetail: Discovery?
    @State private var replies: [Codable] = []
    @State private var reposts: [Repost] = []
    @State private var reviews: [UserFavorite] = []
    @State private var discoveries: [Discovery] = []
    @State private var isLoading = false
    @State private var hasMoreData = true
    @State private var currentPage = 0
    
    private let pageSize = 20
    
    private var allItems: [Codable] {
        var items: [Codable] = []
        // Only show comments and reviews
        items.append(contentsOf: replies)
        items.append(contentsOf: reviews)
        return items.sorted { getCreationDate(for: $0) > getCreationDate(for: $1) }
    }
    
    private var filteredItems: [Codable] {
        if searchText.isEmpty {
            return allItems
        } else {
            return allItems.filter { matchesSearch($0) }
        }
    }
    
    var body: some View {
        VStack(spacing: 20) {
            if isLoading && replies.isEmpty {
                ProgressView()
                    .padding(.top, 20)
            } else if filteredItems.isEmpty {
                EmptyRepliesView()
                    .padding(.horizontal, 20)
            } else {
                repliesContent
            }
        }
        .onAppear {
            if replies.isEmpty && reposts.isEmpty && reviews.isEmpty && discoveries.isEmpty {
                loadReplies()
            }
        }
        .onChange(of: searchText) { _ in
            // Search is handled by filteredItems computed property
        }
        .onChange(of: navigationState) { newState in
            if let state = newState {
                handleRepliesNavigation(state)
            }
        }
    }
    
    @ViewBuilder
    private var repliesContent: some View {
        LazyVStack(spacing: 12) {
            ForEach(Array(filteredItems.enumerated()), id: \.offset) { index, item in
                itemView(item, at: index)
                    .onAppear {
                        if index >= filteredItems.count - 3 && hasMoreData && !isLoading {
                            loadMoreReplies()
                        }
                    }
            }
            
            if isLoading && !replies.isEmpty {
                ProgressView()
                    .padding(.top, 10)
            }
        }
        .padding(.horizontal, 16)
    }
    
    @ViewBuilder
    private func itemView(_ item: Codable, at index: Int) -> some View {
        if let reviewComment = item as? ReviewComment {
            commentView(reviewComment, at: index)
        } else if let discoveryComment = item as? DiscoveryComment {
            commentView(discoveryComment, at: index)
        } else if let review = item as? UserFavorite {
            reviewView(review, at: index)
        }
    }
    
    @ViewBuilder
    private func repostView(_ repost: Repost, at index: Int) -> some View {
        RepostRowView(repost: repost)
    }
    
    @ViewBuilder
    private func reviewView(_ review: UserFavorite, at index: Int) -> some View {
        FeedReviewCard(
            favorite: review,
            profile: review.user,
            onUserTapped: {
                if let idStr = review.user?.id, let userId = UUID(uuidString: idStr) {
                    DeepLinkService.shared.navigateToProfile(userId: userId)
                }
            },
            onCardTapped: { selectedReviewForDetail = review },
            onAlbumArtTapped: { selectedReviewForDetail = review },
            onDelete: { Task { await loadReplies() } }
        )
    }
    
    @ViewBuilder
    private func discoveryView(_ discovery: Discovery, at index: Int) -> some View {
        FeedDiscoveryCompactCard(
            discovery: discovery,
            profile: discovery.user,
            onUserTapped: {
                if let id = UUID(uuidString: discovery.user?.id ?? "") {
                    DeepLinkService.shared.navigateToProfile(userId: id)
                }
            },
            onCardTapped: { activeDiscoveryForDetail = discovery },
            onAlbumArtTapped: { activeDiscoveryForDetail = discovery }
        )
    }
    
    @ViewBuilder
    private func commentView(_ item: Codable, at index: Int) -> some View {
        TwitterCommentRow(
            parent: getParentType(for: item),
            comment: item,
            onReply: { },
            onDelete: { Task { await loadReplies() } },
            navigateToParent: true
        )
    }
    
    // MARK: - Helper Functions
    
    private func loadReplies() {
        Task {
            await loadRepliesAsync()
        }
    }
    
    private func loadMoreReplies() {
        guard !isLoading && hasMoreData else { return }
        currentPage += 1
        Task {
            await loadRepliesAsync()
        }
    }
    
    private func loadRepliesAsync() async {
        guard let userId = viewModel.user?.id else { return }
        
        await MainActor.run {
            isLoading = true
        }
        
        do {
            guard let userUUID = UUID(uuidString: userId) else { return }
            
            // Load reposts (enriched)
            let newReposts = try await RepostService.shared.getUserReposts(userId: userUUID, limit: pageSize, offset: currentPage * pageSize)
            
            // Load replies (comments across reviews and discoveries)
            let newReplies = try await ReviewCommentService.shared.getAllUserComments(userId: userUUID, limit: pageSize, offset: currentPage * pageSize)
            
            // Load user's reviews
            let newReviews = try await UnifiedReviewService.shared.fetchUserReviews(userId: userId, limit: pageSize, offset: currentPage * pageSize)
            
            // Load user's discoveries
            let newDiscoveries = try await DiscoveryService.shared.fetchDiscoveriesForUser(userId: userId)
            
            await MainActor.run {
                if currentPage == 0 {
                    // First load - replace all data
                    self.reposts = newReposts
                    self.replies = newReplies
                    self.reviews = newReviews
                    self.discoveries = newDiscoveries
                } else {
                    // Subsequent loads - append new data
                    self.reposts.append(contentsOf: newReposts)
                    self.replies.append(contentsOf: newReplies)
                    self.reviews.append(contentsOf: newReviews)
                    self.discoveries.append(contentsOf: newDiscoveries)
                }
                
                // Check if we have more data (use the max count between comments and reviews)
                let pagedCounts = [newReplies.count, newReviews.count]
                self.hasMoreData = pagedCounts.max() ?? 0 == pageSize
                
                self.isLoading = false
            }
        } catch {
            print("Error loading replies: \(error)")
            await MainActor.run {
                self.isLoading = false
            }
        }
    }
    
    private func getCreationDate(for item: Codable) -> Date {
        if let repost = item as? Repost { return repost.createdAt }
        if let comment = item as? ReviewComment { return comment.createdAt }
        if let comment = item as? DiscoveryComment { return comment.createdAt }
        if let review = item as? UserFavorite { return review.createdAt }
        // Discoveries are not shown in this view
        return Date.distantPast
    }
    
    private func matchesSearch(_ item: Codable) -> Bool {
        let q = searchText.lowercased()
        if let comment = item as? ReviewComment { return comment.content.lowercased().contains(q) }
        if let comment = item as? DiscoveryComment { return comment.content.lowercased().contains(q) }
        if let review = item as? UserFavorite {
            return (review.title?.lowercased().contains(q) ?? false) ||
                   (review.artist?.lowercased().contains(q) ?? false) ||
                   (review.review?.lowercased().contains(q) ?? false)
        }
        return false
    }
    
    private func getParentType(for item: Codable) -> TwitterCommentRow.ParentType {
        if let reviewComment = item as? ReviewComment {
            return .review(id: reviewComment.reviewId)
        } else if let discoveryComment = item as? DiscoveryComment {
            return .discovery(id: discoveryComment.discoveryId)
        }
        return .review(id: "") // Default fallback
    }
    
    private func handleRepliesNavigation(_ state: RepliesNavigationState) {
        Task {
            switch state {
            case .review(let reviewId):
                // Fallback to async fetch since we're using direct bindings for faster navigation
                if let review = await viewModel.fetchReview(byId: reviewId) {
                    await MainActor.run {
                        self.selectedReviewForDetail = review
                        self.navigationState = nil // Clear the navigation state
                    }
                }
            case .discovery(let discoveryId):
                // Fallback to async fetch since we're using direct bindings for faster navigation
                if let discoveryIdUUID = UUID(uuidString: discoveryId),
                   let discovery = try? await DiscoveryService.shared.fetchDiscoveryById(discoveryIdUUID) {
                    await MainActor.run {
                        self.activeDiscoveryForDetail = discovery
                        self.navigationState = nil // Clear the navigation state
                    }
                }
            case .comment(let commentId, let parentType):
                // For comments, we need to navigate to the parent content first
                switch parentType {
                case .review(let reviewId):
                    // Fallback to async fetch since we're using direct bindings for faster navigation
                    if let review = await viewModel.fetchReview(byId: reviewId) {
                        await MainActor.run {
                            self.selectedReviewForDetail = review
                            self.navigationState = nil // Clear the navigation state
                        }
                    }
                case .discovery(let discoveryId):
                    // Fallback to async fetch since we're using direct bindings for faster navigation
                    if let discoveryIdUUID = UUID(uuidString: discoveryId),
                       let discovery = try? await DiscoveryService.shared.fetchDiscoveryById(discoveryIdUUID) {
                        await MainActor.run {
                            self.activeDiscoveryForDetail = discovery
                            self.navigationState = nil // Clear the navigation state
                        }
                    }
                }
            }
        }
    }
}

struct EmptyRepliesView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "bubble.left.and.bubble.right")
                .appTextStyle(.display)
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text("No Replies Yet")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("Your replies to reviews and discoveries will appear here")
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}
