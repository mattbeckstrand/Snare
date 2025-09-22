import SwiftUI

struct HomeFeedView: View {
    @ObservedObject var viewModel: HomeViewModel
    @ObservedObject var homeViewCache: HomeViewCacheManager
    
    @Binding var selectedFeedSegment: Int
    @Binding var selectedScenarioForResults: Scenario?
    @Binding var selectedProfileId: String?
    @Binding var selectedReviewItem: FeedItem?
    @Binding var autoFocusComposer: Bool
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if selectedFeedSegment == 0 {
                // FOLLOWING FEED (existing behavior using cached data)
                if !homeViewCache.cachedFollowingActivity.isEmpty {
                    // Main list without scenarios (avoid duplication)
                    let nonScenarioActivities: [FeedItem] = homeViewCache.cachedFollowingActivity.filter { item in
                        if case .scenario = item { return false } else { return true }
                    }
                    LazyVStack(spacing: 4) {
                        ForEach(Array(nonScenarioActivities.enumerated()), id: \ .element.id) { index, activity in
                            FeedItemRow(
                                activity: activity,
                                onUserTapped: { id in
                                    selectedProfileId = id
                                },
                                onCardTapped: {
                                    if case .review(let fav, _) = activity {
                                        Task.detached {
                                            try? await ReviewCommentService.shared.prefetchComments(for: fav.id.uuidString)
                                        }
                                    }
                                    if case .discovery(let disc, _) = activity {
                                        Task.detached {
                                            try? await DiscoveryCommentService.shared.prefetchComments(for: disc.id.uuidString)
                                        }
                                    }
                                    autoFocusComposer = false
                                    selectedReviewItem = activity
                                },
                                onAlbumArtTapped: {
                                },
                                onCommentTapped: {
                                    autoFocusComposer = true
                                    selectedReviewItem = activity
                                },
                                onDeleteReview: { _ in },
                                onDeleteDiscovery: { _ in },
                                onViewScenarioResults: { sc in
                                    selectedScenarioForResults = sc
                                }
                            )
                                .onAppear { 
                                    if index == 0 {
                                        let count = nonScenarioActivities.count
                                        let itemId = activity.id
                                        print("[HomeView] UI: Following feed (non-scenarios) rendered with \(count) items, first item: \(itemId)")
                                    }
                                    viewModel.loadMoreFollowingActivityIfNeeded(currentItem: activity) 
                                }
                        }
                        if viewModel.displayedFollowingActivity.count < viewModel.followingActivity.count {
                            ProgressView().padding()
                        }
                    }
                    .padding(.top, 4)
                    .padding(.horizontal, 12)
                } else if homeViewCache.isFeedLoading {
                    VStack(spacing: 8) {
                        if let feedError = homeViewCache.feedError {
                            HStack(spacing: 8) {
                                Image(systemName: "wifi.exclamationmark").foregroundColor(.orange)
                                Text(feedError).appTextStyle(.secondary).foregroundColor(.orange)
                            }
                            .padding(.vertical, 8)
                        }
                        ForEach(0..<3) { _ in FeedCardSkeleton() }
                        Spacer()
                    }
                } else {
                    Text("No activity yet. Follow some people to see what they're listening to!")
                        .appTextStyle(.secondary).foregroundColor(.gray).padding(.horizontal, 20)
                }
            } else {
                // FOR YOU FEED (global posts excluding reposts)
                Group {
                    if !viewModel.displayedForYouActivity.isEmpty {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(viewModel.displayedForYouActivity.enumerated()), id: \ .element.id) { _, activity in
                                FeedItemRow(
                                    activity: activity,
                                    onUserTapped: { id in
                                        selectedProfileId = id
                                    },
                                    onCardTapped: {
                                        if case .review(let fav, _) = activity {
                                            Task.detached {
                                                try? await ReviewCommentService.shared.prefetchComments(for: fav.id.uuidString)
                                            }
                                        }
                                        if case .discovery(let disc, _) = activity {
                                            Task.detached {
                                                try? await DiscoveryCommentService.shared.prefetchComments(for: disc.id.uuidString)
                                            }
                                        }
                                        autoFocusComposer = false
                                        selectedReviewItem = activity
                                    },
                                    onAlbumArtTapped: {
                                    },
                                    onCommentTapped: {
                                        autoFocusComposer = true
                                        selectedReviewItem = activity
                                    },
                                    onDeleteReview: { _ in },
                                    onDeleteDiscovery: { _ in }
                                )
                                    .onAppear { viewModel.loadMoreForYouActivityIfNeeded(currentItem: activity) }
                            }
                            if viewModel.displayedForYouActivity.count < viewModel.forYouActivity.count {
                                ProgressView().padding()
                            }
                        }
                        .padding(.top, 4)
                        .padding(.horizontal, 12)
                    } else if viewModel.isForYouLoading {
                        VStack(spacing: 8) {
                            ForEach(0..<3) { _ in FeedCardSkeleton() }
                            Spacer()
                        }
                    } else if let err = viewModel.forYouFeedError {
                        HStack(spacing: 8) {
                            Image(systemName: "wifi.exclamationmark").foregroundColor(.orange)
                            Text(err).appTextStyle(.secondary).foregroundColor(.orange)
                        }
                        .padding(.horizontal, 20)
                    }
                }
                // Prefetch avatars for top authors in For You when list is available
                .onAppear {
                    if PerformanceFeatures.enableAvatarPrefetch {
                        let authors = viewModel.displayedForYouActivity
                            .compactMap { $0.user }
                        AvatarPrefetcher.shared.prefetchFirst(users: authors, count: 8)
                    }
                }
            }
        }
    }
    
}
