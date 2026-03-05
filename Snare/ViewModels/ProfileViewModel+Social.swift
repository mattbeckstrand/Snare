import Foundation

// MARK: - Social (Followers, Following, Reply Counts)

extension ProfileViewModel {

    // MARK: - Optimized Methods

    func fetchFollowerInfoOptimized() async {
        // Try cache first
        if let cachedFollowerInfo: FollowerInfo = cacheService.load(type: FollowerInfo.self, for: followerInfoCacheKey) {
            self.followers = cachedFollowerInfo.followers
            self.following = cachedFollowerInfo.following
            self.followerCount = cachedFollowerInfo.followers.count
            self.followingCount = cachedFollowerInfo.following.count
        }

        guard let userId = user?.id else { return }

        do {
            // Fetch followers and following in parallel
            let (followers, following) = await withTaskGroup(of: (String, [Profile]).self) { group in
                group.addTask {
                    do {
                        let currentUserId = try await ProfileService.shared.getCurrentUserId()
                        let followers = try await ProfileService.shared.getFollowers(userId: Foundation.UUID(uuidString: userId) ?? Foundation.UUID(), currentUserId: currentUserId)
                        return ("followers", followers)
                    } catch {
                        return ("followers", [])
                    }
                }

                group.addTask {
                    do {
                        let currentUserId = try await ProfileService.shared.getCurrentUserId()
                        let following = try await ProfileService.shared.getFollowing(userId: Foundation.UUID(uuidString: userId) ?? Foundation.UUID(), currentUserId: currentUserId)
                        return ("following", following)
                    } catch {
                        return ("following", [])
                    }
                }

                var results: [String: [Profile]] = [:]
                for await (key, value) in group {
                    results[key] = value
                }

                let followers = results["followers"] ?? []
                let following = results["following"] ?? []

                return (followers, following)
            }

            await MainActor.run {
                self.followers = followers
                self.following = following
                self.followerCount = followers.count
                self.followingCount = following.count

                // Cache the result
                self.cacheService.save(object: FollowerInfo(followers: followers, following: following), for: self.followerInfoCacheKey)
            }
        } catch {
            await MainActor.run {
                self._error = error
            }
        }
    }

    func fetchReplyCountOptimized() async {
        guard let session = AuthService.shared.session else { return }

        let userId = session.user.id

        do {
            // Get all 4 types of content shown in RepliesView (same as full fetchReplyCount)
            async let commentCount = ReviewCommentService.shared.getAllUserCommentCount(userId: userId)
            async let repostCount = RepostService.shared.getUserRepostCount(userId: userId)
            async let reviewCount = SupabaseService.shared.getUserFavoriteCount(userId: userId)
            async let discoveryCount = SupabaseService.shared.getUserDiscoveryCount(userId: userId)

            let (comments, reposts, reviews, discoveries) = try await (commentCount, repostCount, reviewCount, discoveryCount)
            let totalCount = comments + reposts + reviews + discoveries

            await MainActor.run {
                self.replyCount = totalCount
                // Persist reply and review counts for hydration
                if let uid = self.user?.id ?? AuthService.shared.session?.user.id.uuidString {
                    CacheService.shared.save(object: totalCount, for: "user_reply_count_\(uid)")
                    CacheService.shared.save(object: reviews, for: "user_review_count_\(uid)")
                    self.cachedReviewCount = max(self.cachedReviewCount, reviews)
                    print("[ProfileVM] Saved replyCount=\(totalCount), reviewCount=\(reviews) to cache for user=\(uid)")
                }
            }
        } catch {
            await MainActor.run {
                self.replyCount = 0
            }
        }
    }

    // MARK: - Standard Methods

    func fetchFollowerInfo() async {

        if let cachedFollowers: [Profile] = cacheService.load(type: [Profile].self, for: followerInfoCacheKey) {
            self.followers = cachedFollowers
        }

        // Only fetch if we haven't loaded follower info yet
        guard !hasLoadedFollowerInfo else {
            return
        }

        do {
            let relationshipService = RelationshipService.shared

            // Get current user ID
            guard let session = AuthService.shared.session else {
                throw NSError(domain: "ProfileViewModel", code: 401, userInfo: [NSLocalizedDescriptionKey: "No active session"])
            }
            let userId = session.user.id

            async let followersTask = profileService.getFollowers(userId: userId, currentUserId: userId)
            async let followingTask = profileService.getFollowing(userId: userId, currentUserId: userId)

            let (fetchedFollowers, fetchedFollowing) = try await (followersTask, followingTask)

            await MainActor.run {
                if self.followers != fetchedFollowers {
                    self.followers = fetchedFollowers
                    self.cacheService.save(object: fetchedFollowers, for: self.followerInfoCacheKey)
                }
                self.following = fetchedFollowing
                self.followerCount = fetchedFollowers.count
                self.followingCount = fetchedFollowing.count
                self.hasLoadedFollowerInfo = true
            }
        } catch {
            await MainActor.run {
                self._error = error
            }
        }
    }

    func fetchReplyCount() async {
        // Try to load from cache first
        if let cachedCount: Int = cacheService.load(type: Int.self, for: replyCountCacheKey) {
            self.replyCount = cachedCount
        }

        do {
            guard let session = AuthService.shared.session else {
                throw NSError(domain: "ProfileViewModel", code: 401, userInfo: [NSLocalizedDescriptionKey: "No active session"])
            }
            let userId = session.user.id

            // Get all 4 types of content shown in RepliesView
            async let commentCount = ReviewCommentService.shared.getAllUserCommentCount(userId: userId)
            async let repostCount = RepostService.shared.getUserRepostCount(userId: userId)
            async let reviewCount = SupabaseService.shared.getUserFavoriteCount(userId: userId)
            async let discoveryCount = SupabaseService.shared.getUserDiscoveryCount(userId: userId)

            let (comments, reposts, reviews, discoveries) = try await (commentCount, repostCount, reviewCount, discoveryCount)
            let totalCount = comments + reposts + reviews + discoveries

            await MainActor.run {
                self.replyCount = totalCount
                self.cacheService.save(object: totalCount, for: self.replyCountCacheKey)
            }
        } catch {
            // Handle error silently
        }
    }

    func forceRefreshReplyCount() async {
        cacheService.remove(for: replyCountCacheKey)
        await fetchReplyCount()
    }
}
