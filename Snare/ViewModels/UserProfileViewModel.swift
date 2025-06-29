import SwiftUI

@MainActor
class UserProfileViewModel: ObservableObject {
    @Published var user: Profile?
    @Published var relationshipStatus: RelationshipStatus = .notFollowing
    @Published var followers: [Profile] = []
    @Published var following: [Profile] = []
    @Published var isLoading = true
    @Published var error: String?

    private let profileService = ProfileService.shared
    private let relationshipService = RelationshipService.shared

    func loadData(for userID: UUID, currentUserID: String) async {
        self.isLoading = true
        self.error = nil

        do {
            // Fetch user profile, followers, and following in parallel
            async let userProfile = profileService.fetchUserProfile(userId: userID.uuidString)
            async let followersList = relationshipService.fetchFollowers(for: userID)
            async let followingList = relationshipService.fetchFollowing(for: userID)
            async let status = relationshipService.getRelationshipStatus(for: userID)

            self.user = try await userProfile
            self.followers = try await followersList
            self.following = try await followingList
            self.relationshipStatus = try await status
            
        } catch let fetchError {
            self.error = "Failed to load profile: \(fetchError.localizedDescription)"
        }

        self.isLoading = false
    }

    func followUser(targetUserID: UUID) async {
        do {
            try await relationshipService.follow(userId: targetUserID)
            // We should probably update the status based on the result, e.g., to 'pending'
            self.relationshipStatus = .pending
        } catch let followError {
            self.error = "Error following user: \(followError.localizedDescription)"
        }
    }

    func unfollowUser(targetUserID: UUID) async {
        do {
            try await relationshipService.unfollow(userId: targetUserID)
            self.relationshipStatus = .notFollowing
        } catch let unfollowError {
            self.error = "Error unfollowing user: \(unfollowError.localizedDescription)"
        }
    }
} 