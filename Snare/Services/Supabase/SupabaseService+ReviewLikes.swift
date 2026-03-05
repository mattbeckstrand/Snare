import Foundation

// MARK: - Review Likes

extension SupabaseService {

    /// Like a review
    func likeReview(_ reviewId: String) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "SupabaseService", code: -1, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }

        let like = ReviewLikeInsert(
            user_id: user.id.uuidString,
            review_id: reviewId
        )

        do {
            let result = try await client.database
                .from("review_likes")
                .upsert(like, onConflict: "user_id,review_id")
                .execute()

            // Send notification to review author (Swift-based approach like reposts)
            await sendLikeNotification(reviewId: reviewId, from: user.id.uuidString)

        } catch {
            throw error
        }
    }

    private func sendLikeNotification(reviewId: String, from likerId: String) async {
        do {
            // Get review details
            let review: [UserFavorite] = try await client.database
                .from("reviews")
                .select()
                .eq("id", value: reviewId)
                .execute()
                .value

            guard let reviewData = review.first else {
                return
            }

            // Don't send notification if liking own review
            if reviewData.userId == likerId {
                return
            }

            // Get liker profile
            let likerProfile: [Profile] = try await client.database
                .from("profiles")
                .select()
                .eq("id", value: likerId)
                .execute()
                .value

            guard let liker = likerProfile.first else {
                return
            }

            let likerName = liker.displayName ?? liker.username ?? "Someone"

            // Send notification
            await SocialNotificationService.shared.sendLikeNotification(
                to: reviewData.userId,
                from: likerName,
                contentType: "review",
                contentId: reviewId,
                contentTitle: reviewData.title,
                contentArtist: reviewData.artist
            )

        } catch {
            // Error sending like notification
        }
    }

    /// Unlike a review
    func unlikeReview(_ reviewId: String) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }

        try await client.database
            .from("review_likes")
            .delete()
            .eq("user_id", value: user.id.uuidString)
            .eq("review_id", value: reviewId)
            .execute()

    }

    /// Check if user has liked a review
    func hasLikedReview(_ reviewId: String) async throws -> Bool {
        guard let user = authService.session?.user else {
            return false
        }

        let likes: [ReviewLike] = try await client.database
            .from("review_likes")
            .select()
            .eq("user_id", value: user.id.uuidString)
            .eq("review_id", value: reviewId)
            .execute()
            .value

        return !likes.isEmpty
    }

    /// Get like count for a review
    func getLikeCount(for reviewId: String) async throws -> Int {
        let likes: [ReviewLike] = try await client
            .from("review_likes")
            .select()
            .eq("review_id", value: reviewId)
            .execute()
            .value

        return likes.count
    }
}
