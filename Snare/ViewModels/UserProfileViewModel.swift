import SwiftUI

@MainActor
class UserProfileViewModel: ObservableObject {
    @Published var user: Profile?
    @Published var relationshipStatus: RelationshipStatus = .notFollowing
    @Published var followers: [Profile] = []
    @Published var following: [Profile] = []
    @Published var isLoading = true
    @Published var error: String?
    
    // User's favorites/reviews
    @Published var favoriteSongs: [UserFavorite] = []
    @Published var favoriteAlbums: [UserFavorite] = []
    @Published var favoriteArtists: [UserFavorite] = []

    private let profileService = ProfileService.shared
    private let relationshipService = RelationshipService.shared
    private let musicService = MusicService.shared

    func loadData(for userID: UUID, currentUserID: String) async {
        print("[UserProfileViewModel] Starting loadData for userID: \(userID), currentUserID: \(currentUserID)")
        
        self.isLoading = true
        self.error = nil

        do {
            print("[UserProfileViewModel] Fetching user profile...")
            // Convert currentUserID string to UUID for relationship status check
            guard let currentUserUUID = UUID(uuidString: currentUserID) else {
                throw NSError(domain: "UserProfileViewModel", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid current user ID"])
            }
            
            // Fetch user profile, followers, following, and favorites in parallel
            async let userProfile = profileService.fetchUserProfile(userId: userID.uuidString)
            async let followersList = relationshipService.fetchFollowers(for: userID)
            async let followingList = relationshipService.fetchFollowing(for: userID)
            async let status = relationshipService.getRelationshipStatus(for: userID, currentUserId: currentUserUUID)
            async let favorites = musicService.fetchUserFavorites(for: userID.uuidString)

            self.user = try await userProfile
            self.followers = try await followersList
            self.following = try await followingList
            self.relationshipStatus = try await status
            let userFavorites = try await favorites
            
            // Organize favorites by type
            self.favoriteSongs = userFavorites.filter { $0.itemType == "song" }
            self.favoriteAlbums = userFavorites.filter { $0.itemType == "album" }
            self.favoriteArtists = userFavorites.filter { $0.itemType == "artist" }
            
            print("[UserProfileViewModel] Successfully loaded user: \(self.user?.username ?? "nil")")
            print("[UserProfileViewModel] Followers: \(self.followers.count), Following: \(self.following.count)")
            print("[UserProfileViewModel] Favorites - Songs: \(self.favoriteSongs.count), Albums: \(self.favoriteAlbums.count), Artists: \(self.favoriteArtists.count)")
            print("[UserProfileViewModel] Relationship status: \(self.relationshipStatus)")
            
        } catch let fetchError {
            print("[UserProfileViewModel] Error loading profile: \(fetchError.localizedDescription)")
            self.error = "Failed to load profile: \(fetchError.localizedDescription)"
        }

        self.isLoading = false
        print("[UserProfileViewModel] loadData completed. isLoading: \(self.isLoading)")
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