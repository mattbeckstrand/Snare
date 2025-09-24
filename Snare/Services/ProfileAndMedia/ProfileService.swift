import Foundation
import Supabase
import SwiftUI

@MainActor
class ProfileService {
    static let shared = ProfileService()

    private let client: SupabaseClient
    private let cacheService = CacheService.shared
    
    // Cache keys
    private func currentUserProfileKey() -> String {
        if let uid = AuthService.shared.session?.user.id.uuidString {
            return "current_user_profile_\(uid)"
        }
        return "current_user_profile"
    }
    private let userProfileCacheKey = "user_profile_"
    
    // Cache durations
    private let currentUserProfileTTL: TimeInterval = 1800 // 30 minutes
    private let userProfileTTL: TimeInterval = 900 // 15 minutes

    private init() {
        // Reuse the global Supabase client so auth sessions are shared app-wide.
        self.client = SupabaseService.shared.client
    }

    // MARK: - Profile Operations

    func fetchCurrentUserProfileAsync() async throws -> Profile {
        // Try cache first for instant response
        if let cachedProfile: Profile = cacheService.load(type: Profile.self, for: currentUserProfileKey(), ttl: currentUserProfileTTL) {
            return cachedProfile
        }
        
        let userId = try await client.auth.session.user.id
        
        // Use the Supabase client's select method to ensure all fields are included
        let response: [Profile] = try await client
            .from("profiles")
            .select()
            .eq("id", value: userId)
            .execute()
            .value
        
        guard let profile = response.first else {
            throw NSError(domain: "ProfileService", code: 404, userInfo: [NSLocalizedDescriptionKey: "User not found"])
        }
        

        
        // Cache the profile
        cacheService.save(object: profile, for: currentUserProfileKey())
        
        return profile
    }

    func fetchUserProfile(userId: String, currentUserId: UUID? = nil) async throws -> Profile {
        // If requesting the currently authenticated user, delegate to the unified path
        if let sessionUserId = try? await client.auth.session.user.id.uuidString, sessionUserId == userId {
            return try await fetchCurrentUserProfileAsync()
        }
        let cacheKey = "\(userProfileCacheKey)\(userId)"
        
        // Try cache first for instant response
        if let cachedProfile: Profile = cacheService.load(type: Profile.self, for: cacheKey, ttl: userProfileTTL) {
            // Check if current user is blocked by the profile owner
            if let currentUserId = currentUserId {
                let isBlocked = (try? await BlockService.shared.isUserBlocked(by: UUID(uuidString: userId)!, blockedId: currentUserId)) ?? false
                if isBlocked {
                    throw AuthError.profileNotFound // Return same error as if profile doesn't exist
                }
            }
            return cachedProfile
        }
        
        let response: [Profile] = try await client
            .from("profiles")
            .select()
            .eq("id", value: userId)
            .execute()
            .value
        
        guard let profile = response.first else {
            throw AuthError.profileNotFound
        }
        
        // Check if current user is blocked by the profile owner
        if let currentUserId = currentUserId {
            let isBlocked = (try? await BlockService.shared.isUserBlocked(by: UUID(uuidString: userId)!, blockedId: currentUserId)) ?? false
            if isBlocked {
                throw AuthError.profileNotFound // Return same error as if profile doesn't exist
            }
        }
        
        // Cache the profile
        cacheService.save(object: profile, for: cacheKey)
        
        return profile
    }

    func updateProfile(_ profile: Profile) async throws -> Profile {
        let idString: String
        if let uuid = profile.id as? UUID {
            idString = uuid.uuidString
        } else {
            idString = String(describing: profile.id)
        }
        
        struct ProfileUpdate: Encodable {
            let id: String
            let username: String?
            let display_name: String?
            let bio: String?
            let avatar_url: String?
            let website_links: [String]?
            let favorite_genre: String?
            let favorite_artist: String?
            let favorite_album: String?
            let favorite_song: String?
        }
        
        let profileData = ProfileUpdate(
            id: idString,
            username: profile.username,
            display_name: profile.display_name,
            bio: profile.bio,
            avatar_url: profile.avatarURL,
            website_links: profile.website_links,
            favorite_genre: profile.favoriteGenre,
            favorite_artist: profile.favoriteArtist,
            favorite_album: profile.favoriteAlbum,
            favorite_song: profile.favoriteSong
        )
        
        // Debug: log outgoing profile update payload (redact long fields)
        print("[ProfileService] updateProfile id=\(idString) username=\(profile.username ?? "nil") first=\(profile.first_name ?? "nil") last=\(profile.last_name ?? "nil") display_name=\(profile.displayName ?? "nil")")

        let updatedRows: [Profile] = try await client.database
            .from("profiles")
            .update(profileData)
            .eq("id", value: idString)
            .select()
            .execute()
            .value

        guard let updated = updatedRows.first else {
            throw NSError(domain: "ProfileService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to fetch updated profile"])
        }

        print("[ProfileService] updateProfile success for id=\(idString)")

        // Persist the updated profile into caches so UI reflects changes immediately
        cacheService.save(object: updated, for: currentUserProfileKey())
        cacheService.save(object: updated, for: "user_profile_\(idString)")
        cacheService.save(object: updated, for: "profile_cache")
        let sharedKey = "shared_current_user_profile_\(idString)"
        cacheService.save(object: updated, for: sharedKey)
        // Also update the shared data manager live value
        await SharedDataManager.shared.currentUserProfile = updated

        return updated
    }

    func completeOnboardingProfile(userId: String, username: String, displayName: String, bio: String?, avatarUrl: String?, websiteLinks: [String]?) async throws {
        struct ProfileUpdate: Encodable {
            let username: String
            let display_name: String
            let name: String
            let bio: String?
            let avatar_url: String?
            let website_links: [String]?
            let onboarding_step: String
        }
        
        let update = ProfileUpdate(
            username: username,
            display_name: displayName,
            name: displayName,
            bio: bio,
            avatar_url: avatarUrl,
            website_links: websiteLinks,
            onboarding_step: "platform"
        )
        
        try await client
            .from("profiles")
            .update(update)
            .eq("id", value: userId)
            .execute()
        
        // Clear the cache to ensure we get the updated profile
        cacheService.remove(for: currentUserProfileKey())
    }

    // Update onboarding step for the current user
    func updateOnboardingStep(_ step: String?) async throws {
        let session = try await client.auth.session
        let userId = session.user.id
        struct StepUpdate: Encodable { let onboarding_step: String? }
        _ = try await client
            .from("profiles")
            .update(StepUpdate(onboarding_step: step))
            .eq("id", value: userId.uuidString)
            .execute()
        // Invalidate cache
        cacheService.remove(for: currentUserProfileKey())
        Analytics.shared.capture(.onboardingStepChanged, properties: ["step": step ?? "null"]) 
    }

    // Mark onboarding completed and clear step
    func markOnboardingCompleted() async throws {
        let session = try await client.auth.session
        let userId = session.user.id
        struct CompleteUpdate: Encodable { let onboarding_completed: Bool; let onboarding_step: String? }
        _ = try await client
            .from("profiles")
            .update(CompleteUpdate(onboarding_completed: true, onboarding_step: nil))
            .eq("id", value: userId.uuidString)
            .execute()
        cacheService.remove(for: currentUserProfileKey())
        Analytics.shared.capture(.onboardingCompleted)
    }

    func uploadProfileImage(_ image: UIImage) async throws -> String {
        guard let imageData = image.jpegData(compressionQuality: 0.8) else {
            throw NSError(domain: "ProfileService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Failed to convert image to data"])
        }
        
        let fileName = "\(UUID().uuidString).jpg"
        let path = "profile_images/\(fileName)"
        
        try await client.storage
            .from("profile-images")
            .upload(
                path: path,
                file: imageData,
                options: FileOptions(contentType: "image/jpeg")
            )
        
        let url = try client.storage
            .from("profile-images")
            .getPublicURL(path: path)
        
        return url.absoluteString
    }
    
    // MARK: - Blocking Filtering
    
    private func filterBlockedUsers(from profiles: [Profile], currentUserId: UUID) async -> [Profile] {
        do {
            let blockedUsers = try await BlockService.shared.getBlockedUsers(for: currentUserId)
            let blockedUserIds = Set(blockedUsers.map { $0.id })
            
            return profiles.filter { profile in
                return !blockedUserIds.contains(profile.id)
            }
        } catch {
            // If filtering fails, return original profiles
            return profiles
        }
    }
    
    private func filterUsersWhoBlockedMe(from profiles: [Profile], currentUserId: UUID) async -> [Profile] {
        do {
            let usersWhoBlockedMe = try await BlockService.shared.getUsersWhoBlockedMe(userId: currentUserId)
            let usersWhoBlockedMeSet = Set(usersWhoBlockedMe)
            
            return profiles.filter { profile in
                guard let profileUserId = UUID(uuidString: profile.id) else { return true }
                return !usersWhoBlockedMeSet.contains(profileUserId)
            }
        } catch {
            // If filtering fails, return original profiles
            return profiles
        }
    }

    func isUsernameTaken(_ username: String, excludingUserId: String? = nil) async throws -> Bool {
        var query = client.database
            .from("profiles")
            .select()
            .eq("username", value: username)
        if let userId = excludingUserId {
            query = query.neq("id", value: userId)
        }
        let profiles: [Profile] = try await query.execute().value
        return !profiles.isEmpty
    }

    // MARK: - Profile Comments
    
    func addProfileComment(comment: ProfileCommentInsert) async throws -> ProfileComment {
        let response: [ProfileComment] = try await client.database
            .from("profile_comments")
            .insert(comment)
            .execute()
            .value
        
        guard let newComment = response.first else {
            throw NSError(domain: "ProfileService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to add comment"])
        }
        return newComment
    }
    
    func fetchProfileComments(profileId: UUID) async throws -> [ProfileComment] {
        let response: [ProfileComment] = try await client.database
            .from("profile_comments")
            .select()
            .eq("profile_id", value: profileId.uuidString)
            .execute()
            .value
        return response
    }
    
    func deleteProfileComment(commentId: UUID) async throws {
        _ = try await client.database
            .from("profile_comments")
            .delete()
            .eq("id", value: commentId.uuidString)
            .execute()
    }
    
    // Search users by username or display name
    func searchUsers(query: String) async throws -> [User] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }

        return try await client.database
            .from("profiles")
            .select()
            .or("username.ilike.%\(query)%,display_name.ilike.%\(query)%")
            .execute()
            .value
    }
    
    // MARK: - Followers

    func getFollowers(userId: UUID, currentUserId: UUID? = nil) async throws -> [Profile] {
        struct FollowerWithProfile: Codable {
            let follower: Profile
        }
        let response: [FollowerWithProfile] = try await client.database
            .from("user_relationships")
            .select("follower:follower_id(*)")
            .eq("following_id", value: userId.uuidString)
            .eq("status", value: "following")
            .execute()
            .value
        
        var profiles = response.map { $0.follower }
        
        // Filter out blocked users if currentUserId is provided
        if let currentUserId = currentUserId {
            profiles = await filterBlockedUsers(from: profiles, currentUserId: currentUserId)
        }
        
        return profiles
    }

    func getFollowing(userId: UUID, currentUserId: UUID? = nil) async throws -> [Profile] {
        struct FollowingWithProfile: Codable {
            let following: Profile
        }
        let response: [FollowingWithProfile] = try await client.database
            .from("user_relationships")
            .select("following:following_id(*)")
            .eq("follower_id", value: userId.uuidString)
            .eq("status", value: "following")
            .execute()
            .value
        
        var profiles = response.map { $0.following }
        
        // Filter out blocked users if currentUserId is provided
        if let currentUserId = currentUserId {
            profiles = await filterBlockedUsers(from: profiles, currentUserId: currentUserId)
        }
        
        return profiles
    }
    
    // Fetch tastemakers with follower counts for sorting
    func fetchTastemakers() async throws -> [Profile] {
        let profiles: [Profile] = try await client
            .from("profiles")
            .select("*, follower_count:user_relationships!following_id(count)")
            .eq("tastemaker", value: true)
            .eq("user_relationships.status", value: "following")
            .execute()
            .value
        
        // Get current user ID to filter out users who have blocked them
        guard let currentUserId = try? await client.auth.user().id else { return profiles }
        
        // Filter out users who have blocked the current user
        let filteredProfiles = await filterUsersWhoBlockedMe(from: profiles, currentUserId: currentUserId)
        
        return filteredProfiles
    }

    // MARK: - Additional Profile Operations
    
    // Update user profile with bio, avatarUrl, and websiteLinks
    struct UserProfileUpdate: Encodable {
        let bio: String
        var avatar_url: String?
        let website_links: [String]
    }
    
    func updateUserProfileWithLinks(bio: String, avatarUrl: String?, websiteLinks: [String]) async throws {
        let session = try await client.auth.session
        let userId = session.user.id
        
        var updateStruct = UserProfileUpdate(bio: bio, avatar_url: avatarUrl, website_links: websiteLinks)
        
        if avatarUrl == nil {
            let existingProfile: Profile = try await fetchUserProfile(userId: userId.uuidString)
            updateStruct.avatar_url = existingProfile.avatar_url
        }

        let query = try client.database
            .from("profiles")
            .update(updateStruct)
            .eq("id", value: userId.uuidString)
        try await query.execute()
    }
    
    // Fetch the user's primary music platform
    func getPrimaryMusicPlatform() async throws -> MusicPlatform? {
        let user = try await fetchCurrentUserProfileAsync()
        guard let platformID = user.provider else { return nil }
        let url = URL(string: "\(AppConfig.shared.supabaseUrl)/rest/v1/music_platforms?id=eq.\(platformID)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(AppConfig.shared.supabaseAnonKey)", forHTTPHeaderField: "Authorization")
        request.addValue(AppConfig.shared.supabaseAnonKey, forHTTPHeaderField: "apikey")
        let (data, _) = try await URLSession.shared.data(for: request)
        let platforms = try JSONDecoder().decode([MusicPlatform].self, from: data)
        return platforms.first
    }
    
    // Helper to get the current authenticated user's UUID
    func getCurrentUserId() async throws -> UUID {
        let userIdValue = try await client.auth.session.user.id
        guard let userId = UUID(uuidString: "\(userIdValue)") else {
            throw NSError(domain: "ProfileService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        return userId
    }
    
    func testProfileFetch() async throws {
        guard let accessToken = await SpotifyAuthService.shared.getAccessToken() else {
            throw AuthError.notAuthenticated
        }
        
        let response: [Profile] = try await client
            .from("profiles")
            .select()
            .execute()
            .value
        
        // Test successful
    }

    // MARK: - Privacy & Notification Settings
    
    func updatePrivacySettings(_ privacySettings: PrivacySettings) async throws {
        let session = try await client.auth.session
        let userId = session.user.id
        
        _ = try await client.database
            .from("profiles")
            .update(["privacy_settings": privacySettings])
            .eq("id", value: userId.uuidString)
            .execute()
        
        // Invalidate the cached current-user profile so subsequent fetches get the latest data
        cacheService.remove(for: currentUserProfileKey())
        // Invalidate per-user profile cache (used when viewing profiles by ID)
        cacheService.remove(for: "user_profile_\(userId.uuidString)")
    }
    
    func updateNotificationSettings(_ notificationSettings: NotificationSettings) async throws {
        let session = try await client.auth.session
        let userId = session.user.id
        
        struct NotificationSettingsUpdate: Encodable {
            let notification_settings: NotificationSettings
        }
        
        let updateData = NotificationSettingsUpdate(notification_settings: notificationSettings)
        
        _ = try await client.database
            .from("profiles")
            .update(updateData)
            .eq("id", value: userId.uuidString)
            .execute()
        
        // Invalidate the cached current-user profile so subsequent fetches get the latest data
        cacheService.remove(for: currentUserProfileKey())
        // Invalidate per-user profile cache (used when viewing profiles by ID)
        cacheService.remove(for: "user_profile_\(userId.uuidString)")
    }
    
    // MARK: - Cache Management
    
    /// Invalidate the current user's profile cache to force fresh data fetch
    func invalidateCurrentUserProfileCache() {
        cacheService.remove(for: currentUserProfileKey())
    }
} 
