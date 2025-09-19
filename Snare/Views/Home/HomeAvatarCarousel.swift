import SwiftUI

struct HomeAvatarCarousel: View {
    @ObservedObject var homeViewCache: HomeViewCacheManager
    @ObservedObject var newMusicService: NewMusicIndicatorService
    @ObservedObject var followingMusicVM: FollowingMusicViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        avatarCarouselSection
    }
    
    // Avatar carousel section extracted to avoid modifier scoping issues
    private var avatarCarouselSection: some View {
        Group {
            // PHASE 3 OPTIMIZATION: Use cached data for instant display
            if homeViewCache.presentedFollowingUsers.isEmpty && homeViewCache.isFeedLoading && !homeViewCache.hasAnyCachedData {
                avatarCarouselSkeleton
            } else if homeViewCache.presentedFollowingUsers.isEmpty {
                // Show skeleton until the following users list is ready (prevents single-avatar flash)
                avatarCarouselSkeleton
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 16) {
                        let avatarUsers = homeViewCache.presentedFollowingUsers.isEmpty ? homeViewCache.cachedFollowingUsers : homeViewCache.presentedFollowingUsers
                        ForEach(Array(avatarUsers.enumerated()), id: \.element.id) { index, user in
                            Button(action: {
                                // ULTRA-FAST: Preload listening history in background (non-blocking)
                                Task.detached(priority: .background) {
                                    if let userId = UUID(uuidString: user.id) {
                                        try? await SupabaseService.shared.fetchListeningHistory(userId: userId, limit: 25)
                                    }
                                }
                                // If tapping our own profile, trigger a force resync in background
                                if let currentUserId = authViewModel.user?.id, currentUserId == user.id {
                                    Task.detached(priority: .background) {
                                        await ProfileViewModel.shared.forceRefreshAll()
                                    }
                                }
                                // Freeze avatar order until manual refresh to prevent flashing due to reordering
                                Task { await HomeViewCacheManager.shared.freezeCarouselOrder() }
                                // ULTRA-FAST: Use cached following users for instant sheet opening
                                Task { await followingMusicVM.selectUser(user) }
                            }) {
                                VStack(spacing: 4) {
                                    carouselAvatar(user: user, index: index)
                                        .onAppear {
                                            #if DEBUG
                                            if index == 0 { print("PERF Avatar carousel LazyHStack first render (idx=0)") }
                                            if index == 7 { print("PERF Avatar carousel first8 rendered (idx=7)") }
                                            #endif
                                        }
                                    Text(user.display_name ?? user.username ?? "Unknown")
                                        .font(.caption)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                        .frame(maxWidth: 70)
                                        .foregroundColor(.primary)
                                }
                                .frame(width: 70)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                }
            }
        }
        .onAppear {
            // Prefetch top avatars early (flagged)
            if PerformanceFeatures.enableAvatarPrefetch {
                AvatarPrefetcher.shared.prefetchFirst(users: homeViewCache.cachedFollowingUsers, count: 8)
            }
            #if DEBUG
            if !homeViewCache.cachedFollowingUsers.isEmpty {
                print("PERF Avatar section ready: users=\(homeViewCache.cachedFollowingUsers.count)")
            }
            #endif
            if PerformanceFeatures.staggerFollowingUsersAfterFirstPaint {
                let delayMs = PerformanceFeatures.followingUsersStaggerMs
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
                    _ = await homeViewCache.getFollowingUsers()
                }
            }
            // ULTRA-FAST: Preload listening history for first 3 users in background (non-blocking)
            Task.detached(priority: .background) {
                // Capture the users on the main actor before moving to background
                let usersToPreload = await MainActor.run {
                    return Array(homeViewCache.cachedFollowingUsers.prefix(3))
                }
                // Preload in background without blocking UI
                for user in usersToPreload {
                    if let userId = UUID(uuidString: user.id) {
                        try? await SupabaseService.shared.fetchListeningHistory(userId: userId, limit: 25)
                    }
                }
            }
        }
        .onDisappear {
            // Cancel any remaining avatar prefetches when leaving
            AvatarPrefetcher.shared.cancelAll()
        }
    }
    
    private var avatarCarouselSkeleton: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(0..<5) { _ in
                    VStack(spacing: 4) {
                        SkeletonView()
                            .frame(width: 70, height: 70)
                            .clipShape(Circle())
                        SkeletonView()
                            .frame(width: 60, height: 12)
                            .cornerRadius(4)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
    }
    
    @ViewBuilder
    private func carouselAvatar(user: Profile, index: Int) -> some View {
        #if DEBUG
        ProfileAvatar(
            avatarUrl: user.avatar_url,
            size: 70,
            showNewMusicIndicator: newMusicService.hasNewMusic(for: user.id),
            userId: user.id,
            debugIndex: index
        )
        #else
        ProfileAvatar(
            avatarUrl: user.avatar_url,
            size: 70,
            showNewMusicIndicator: newMusicService.hasNewMusic(for: user.id),
            userId: user.id
        )
        #endif
    }
}
