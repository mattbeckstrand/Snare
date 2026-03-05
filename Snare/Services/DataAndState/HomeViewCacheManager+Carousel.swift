import Foundation

// MARK: - Carousel Freeze/Unfreeze and Sync
extension HomeViewCacheManager {
    /// Freeze the current avatar carousel order. Subsequent data refreshes will not reorder it.
    func freezeCarouselOrder() {
        guard !isCarouselOrderFrozen else { return }
        isCarouselOrderFrozen = true
        // Take a snapshot of the current cached order
        presentedFollowingUsers = cachedFollowingUsers
        // Persist the presented snapshot for instant restore on next launch
        if let uid = authService.session?.user.id.uuidString ?? lastKnownUserId {
            cacheService.save(object: presentedFollowingUsers, for: "homeview_presented_following_users_snapshot_\(uid)")
            // Remember last-known user id for pre-auth restores
            lastKnownUserId = uid
        }
        #if DEBUG
        debugLogCurrentOrders(reason: "freezeCarouselOrder")
        #endif
    }
    /// Unfreeze the avatar carousel and present the current cached order.
    func unfreezeCarouselOrder() {
        isCarouselOrderFrozen = false
        presentedFollowingUsers = cachedFollowingUsers
        // Update persisted snapshot to reflect the latest presented order
        if let uid = authService.session?.user.id.uuidString ?? lastKnownUserId, !presentedFollowingUsers.isEmpty {
            cacheService.save(object: presentedFollowingUsers, for: "homeview_presented_following_users_snapshot_\(uid)")
        }
        #if DEBUG
        debugLogCurrentOrders(reason: "unfreezeCarouselOrder")
        #endif
    }
    /// Keep presented users in sync with cached data while preserving order if frozen.
    func syncPresentedUsersFromCached() {
        if isCarouselOrderFrozen {
            // If cache is temporarily empty during a refresh, keep the current snapshot
            guard !cachedFollowingUsers.isEmpty else {
                #if DEBUG
                debugLogCurrentOrders(reason: "syncPresentedUsersFromCached(frozen-keep-snapshot)")
                #endif
                return
            }
            // Keep the same order of IDs that were already presented, but update their structs from cache.
            let cacheById = Dictionary(uniqueKeysWithValues: cachedFollowingUsers.map { ($0.id.lowercased(), $0) })
            var updated: [Profile] = []
            updated.reserveCapacity(presentedFollowingUsers.count)
            for user in presentedFollowingUsers {
                let key = user.id.lowercased()
                if let fresh = cacheById[key] {
                    updated.append(fresh)
                }
                // If user disappeared from cache (privacy/filter) we drop it from the presented list.
            }
            presentedFollowingUsers = updated
        } else {
            presentedFollowingUsers = cachedFollowingUsers
        }
        // Persist the presented snapshot so first paint on next launch is instant
        if let uid = authService.session?.user.id.uuidString ?? lastKnownUserId, !presentedFollowingUsers.isEmpty {
            cacheService.save(object: presentedFollowingUsers, for: "homeview_presented_following_users_snapshot_\(uid)")
            // Update last-known user id when possible
            lastKnownUserId = uid
        }
        #if DEBUG
        debugLogCurrentOrders(reason: isCarouselOrderFrozen ? "syncPresentedUsersFromCached(frozen)" : "syncPresentedUsersFromCached(live)")
        #endif
    }
    /// Print a concise snapshot of avatar ordering for diagnosis
    func debugLogCurrentOrders(reason: String, limit: Int = 12) {
        #if DEBUG
        let pTop = presentedFollowingUsers.prefix(3).map { ($0.display_name ?? $0.username ?? "?").prefix(10) }.joined(separator: ",")
        let cTop = cachedFollowingUsers.prefix(3).map { ($0.display_name ?? $0.username ?? "?").prefix(10) }.joined(separator: ",")
        print("[AvatarOrder][\(reason)] presented=\(presentedFollowingUsers.count) cached=\(cachedFollowingUsers.count) frozen=\(isCarouselOrderFrozen) top3=[\(pTop)] cachedTop3=[\(cTop)]")
        #endif
    }
}

// MARK: - Timeout Helper
// Note: withTimeout function is now in AsyncUtils.swift
