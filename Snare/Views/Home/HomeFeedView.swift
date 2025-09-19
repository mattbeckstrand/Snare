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
                    // Scenario banner carousel (top)
                    let scenarioItems: [ScenarioWithStats] = homeViewCache.cachedFollowingActivity.compactMap { item in
                        if case .scenario(let sws) = item { return sws } else { return nil }
                    }
                    if !scenarioItems.isEmpty {
                        GeometryReader { geometry in
                            let peekWidth: CGFloat = 12 // show a subtle peek of next card
                            let cardWidth = geometry.size.width - 24 - peekWidth // preserve 12pt outer padding
                            if #available(iOS 17.0, *) {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    LazyHStack(spacing: 12) {
                                        ForEach(Array(scenarioItems.enumerated()), id: \ .element.scenario.id) { index, sws in
                                            ScenarioCard(
                                                scenarioWithStats: sws,
                                                onViewResults: { scenario in
                                                    selectedScenarioForResults = scenario
                                                },
                                                onOwnerTapped: { ownerId in
                                                    selectedProfileId = ownerId
                                                },
                                                showCTA: false,
                                                emphasizeText: false,
                                                compact: true,
                                                fixedHeight: 150
                                            )
                                            .frame(width: cardWidth)
                                            .contentShape(Rectangle())
                                            .padding(.leading, index == 0 ? 12 : 0)
                                            .padding(.trailing, index == scenarioItems.count - 1 ? 12 : 0)
                                        }
                                    }
                                    .scrollTargetLayout()
                                }
                                .scrollTargetBehavior(.viewAligned)
                                .scrollIndicators(.hidden)
                                .scrollClipDisabled()
                                .overlay(alignment: .leading) {
                                    if scenarioItems.count > 1 {
                                        LinearGradient(
                                            colors: [Color.black.opacity(0.10), .clear],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                        .frame(width: 18)
                                        .allowsHitTesting(false)
                                    }
                                }
                                .overlay(alignment: .trailing) {
                                    if scenarioItems.count > 1 {
                                        LinearGradient(
                                            colors: [.clear, Color.black.opacity(0.10)],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                        .frame(width: 18)
                                        .allowsHitTesting(false)
                                    }
                                }
                            } else {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    LazyHStack(spacing: 12) {
                                        ForEach(Array(scenarioItems.enumerated()), id: \ .element.scenario.id) { index, sws in
                                            ScenarioCard(
                                                scenarioWithStats: sws,
                                                onViewResults: { scenario in
                                                    selectedScenarioForResults = scenario
                                                },
                                                onOwnerTapped: { ownerId in
                                                    selectedProfileId = ownerId
                                                },
                                                showCTA: false,
                                                emphasizeText: false,
                                                compact: true,
                                                fixedHeight: 150
                                            )
                                            .frame(width: cardWidth)
                                            .contentShape(Rectangle())
                                            .padding(.leading, index == 0 ? 12 : 0)
                                            .padding(.trailing, index == scenarioItems.count - 1 ? 12 : 0)
                                        }
                                    }
                                    .padding(.horizontal, 0)
                                }
                                .overlay(alignment: .leading) {
                                    if scenarioItems.count > 1 {
                                        LinearGradient(
                                            colors: [Color.black.opacity(0.10), .clear],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                        .frame(width: 18)
                                        .allowsHitTesting(false)
                                    }
                                }
                                .overlay(alignment: .trailing) {
                                    if scenarioItems.count > 1 {
                                        LinearGradient(
                                            colors: [.clear, Color.black.opacity(0.10)],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                        .frame(width: 18)
                                        .allowsHitTesting(false)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .frame(height: 150)
                    }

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
