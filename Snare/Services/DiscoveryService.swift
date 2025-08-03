import Foundation
import Supabase

@MainActor
class DiscoveryService: ObservableObject {
    static let shared = DiscoveryService()
    private let client = SupabaseService.shared.client

    private init() {}

    func createDiscovery(
        userId: String,
        itemType: String,
        itemId: String,
        title: String?,
        artist: String?,
        album: String?,
        message: String?,
        metadata: String?
    ) async throws {
        let discovery = [
            "user_id": userId,
            "item_type": itemType,
            "item_id": itemId,
            "title": title ?? "",
            "artist": artist ?? "",
            "album": album ?? "",
            "message": message ?? "",
            "metadata": metadata ?? ""
        ]
        _ = try await client
            .from("discoveries")
            .insert(discovery)
            .execute()
    }

    func fetchDiscoveries(limit: Int = 50, offset: Int = 0, currentUserId: UUID? = nil) async throws -> [Discovery] {
        let discoveries: [Discovery] = try await client
            .from("discoveries")
            .select("*, user:profiles(*)")
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
        
        // Filter out discoveries from blocked users if currentUserId is provided
        if let currentUserId = currentUserId {
            return await filterBlockedUsers(from: discoveries, currentUserId: currentUserId)
        }
        
        return discoveries
    }
    
    func fetchDiscoveriesFromUsers(_ userIds: [UUID], currentUserId: UUID? = nil) async throws -> [Discovery] {
        guard !userIds.isEmpty else { return [] }
        
        let userIdStrings = userIds.map { $0.uuidString }
        
        let discoveries: [Discovery] = try await client
            .from("discoveries")
            .select("*, user:profiles(*)")
            .in("user_id", values: userIdStrings)
            .order("created_at", ascending: false)
            .limit(50)
            .execute()
            .value
        
        // Filter out discoveries from blocked users if currentUserId is provided
        if let currentUserId = currentUserId {
            return await filterBlockedUsers(from: discoveries, currentUserId: currentUserId)
        }
        
        return discoveries
    }

    func fetchDiscoveriesForUser(userId: String, limit: Int = 50, offset: Int = 0) async throws -> [Discovery] {
        try await client
            .from("discoveries")
            .select("*, user:profiles(*)")
            .eq("user_id", value: userId)
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
    }
    
    func fetchLatestDiscovery(for userId: String) async -> Discovery? {
        do {
            let discoveries: [Discovery] = try await client
                .from("discoveries")
                .select("*, user:profiles(*)")
                .eq("user_id", value: userId)
                .order("created_at", ascending: false)
                .limit(1)
                .execute()
                .value
            return discoveries.first
        } catch {
            print("Failed to fetch latest discovery for user \(userId): \(error)")
            return nil
        }
    }
    
    func fetchDiscoveryById(_ discoveryId: UUID) async throws -> Discovery? {
        let discoveries: [Discovery] = try await client
            .from("discoveries")
            .select("*, user:profiles(*)")
            .eq("id", value: discoveryId.uuidString)
            .limit(1)
            .execute()
            .value
        return discoveries.first
    }
    
    // MARK: - Discovery Like Functionality
    
    /// Like a discovery
    func likeDiscovery(_ discoveryId: String) async throws {
        guard let user = AuthService.shared.session?.user else {
            throw NSError(domain: "DiscoveryService", code: -1, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }
        
        let like = DiscoveryLike(
            id: UUID(),
            userId: user.id,
            discoveryId: UUID(uuidString: discoveryId)!,
            createdAt: Date()
        )
        
        do {
            let result = try await client.database
                .from("discovery_likes")
                .upsert(like, onConflict: "user_id,discovery_id")
                .execute()
            print("✅ [DiscoveryService] Discovery like created successfully")
            
            // Send notification to discovery author (Swift-based approach like reposts)
            await sendLikeNotification(discoveryId: discoveryId, from: user.id.uuidString)
            
        } catch {
            print("❌ [DiscoveryService] Failed to like discovery: \(error)")
            throw error
        }
    }
    
    /// Unlike a discovery
    func unlikeDiscovery(_ discoveryId: String) async throws {
        guard let user = AuthService.shared.session?.user else {
            print("❌ [DiscoveryService] User not authenticated")
            throw NSError(domain: "DiscoveryService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        do {
            let result = try await client.database
                .from("discovery_likes")
                .delete()
                .eq("user_id", value: user.id.uuidString)
                .eq("discovery_id", value: discoveryId)
                .execute()
            print("✅ [DiscoveryService] Discovery unlike successful")
        } catch {
            print("❌ [DiscoveryService] Error unliking discovery: \(error)")
            throw error
        }
    }
    
    /// Check if user has liked a discovery
    func hasLikedDiscovery(_ discoveryId: String) async throws -> Bool {
        guard let user = AuthService.shared.session?.user else {
            return false
        }
        
        do {
            let likes: [DiscoveryLike] = try await client.database
                .from("discovery_likes")
                .select()
                .eq("user_id", value: user.id.uuidString)
                .eq("discovery_id", value: discoveryId)
                .execute()
                .value
            
            return !likes.isEmpty
        } catch {
            throw error
        }
    }
    
    /// Get like count for a discovery
    func getLikeCount(for discoveryId: String) async throws -> Int {
        do {
            let likes: [DiscoveryLike] = try await client.database
                .from("discovery_likes")
                .select()
                .eq("discovery_id", value: discoveryId)
                .execute()
                .value
 
            return likes.count
        } catch {
            throw error
        }
    }

    /// Fetch profiles of users who liked a discovery
    func getLikers(for discoveryId: String) async throws -> [Profile] {
        // Get likes for discovery
        let likes: [DiscoveryLike] = try await client.database
            .from("discovery_likes")
            .select()
            .eq("discovery_id", value: discoveryId)
            .execute()
            .value

        let userIds = likes.map { $0.userId.uuidString }
        guard !userIds.isEmpty else { return [] }

        // Fetch profiles for those user ids
        let profiles: [Profile] = try await client.database
            .from("profiles")
            .select()
            .in("id", values: userIds)
            .execute()
            .value

        return profiles
    }
    
    func fetchPopularAlbums(limit: Int = 20, offset: Int = 0) async throws -> [Album] {
        print("🔄 Starting to fetch popular albums...")
        
        // Fetch from both services
        async let spotifyAlbums = try await SpotifyService.shared.fetchPopularAlbums(limit: limit, offset: offset)
        async let appleMusicAlbums = try await AppleMusicService.shared.fetchPopularAlbums(limit: limit)
        
        var allAlbums: [Album] = []
        
        do {
            let spotify = try await spotifyAlbums
            allAlbums.append(contentsOf: spotify)
            print("🎵 Spotify returned \(spotify.count) popular albums")
        } catch {
            print("❌ Spotify popular albums failed: \(error)")
        }
        
        do {
            let appleMusic = try await appleMusicAlbums
            allAlbums.append(contentsOf: appleMusic)
            print("📱 Apple Music returned \(appleMusic.count) popular albums")
        } catch {
            print("❌ Apple Music popular albums failed: \(error)")
        }
        
        print("🔗 Combined popular albums: \(allAlbums.count)")
        
        // Remove duplicates and apply offset/limit correctly
        let uniqueAlbums = allAlbums.removingDuplicates { a, b in a.title == b.title && a.artist == b.artist }
        
        // Apply offset and limit correctly
        let startIndex = min(offset, uniqueAlbums.count)
        let endIndex = min(startIndex + limit, uniqueAlbums.count)
        let finalAlbums = startIndex < uniqueAlbums.count ? Array(uniqueAlbums[startIndex..<endIndex]) : []
        
        print("📋 Popular albums debug → total=\(allAlbums.count) unique=\(uniqueAlbums.count) offset=\(offset) final=\(finalAlbums.count)")
        print("✅ Popular albums updated: \(finalAlbums.count) albums")
        
        return finalAlbums
    }
    
    // MARK: - Notification Helpers (Deprecated - Now handled by database triggers)
    
    // These functions are no longer needed as notifications are handled by database triggers
    // Keeping for reference but they should not be called
    
    func fetchNewReleases(limit: Int = 20, offset: Int = 0) async throws -> [Album] {
        // Debug logs removed
        
        // Fetch only from Apple Music (Spotify removed due to stale data)
        var allAlbums: [Album]
        do {
            allAlbums = try await AppleMusicService.shared.fetchNewReleases(limit: limit, offset: offset)
        } catch {
            allAlbums = []
        }
        
        // Logs removed
        
        // Remove duplicates and sort by release date
        let uniqueAlbums = allAlbums.removingDuplicates { a, b in a.title.lowercased() == b.title.lowercased() && a.artist.lowercased() == b.artist.lowercased() }
        let sortedAlbums = uniqueAlbums.sorted { 
            ($0.releaseDate ?? Date.distantPast) > ($1.releaseDate ?? Date.distantPast) 
        }
        
        // Apply offset and limit correctly
        let startIndex = min(offset, sortedAlbums.count)
        let endIndex = min(startIndex + limit, sortedAlbums.count)
        let finalAlbums = startIndex < sortedAlbums.count ? Array(sortedAlbums[startIndex..<endIndex]) : []
        
        print("🪄 NewReleases debug → combined=\(allAlbums.count) unique=\(uniqueAlbums.count) sorted=\(sortedAlbums.count) offset=\(offset) final=\(finalAlbums.count)")
        
        // Logs removed
        // print("✅ New releases updated: \(finalAlbums.count) albums")
        
        return finalAlbums
    }
    
    func deleteDiscovery(discoveryId: UUID) async throws {
        try await client
            .from("discoveries")
            .delete()
            .eq("id", value: discoveryId.uuidString)
            .execute()

        // Also delete associated notifications
        // Notifications are now automatically handled by database triggers and foreign key constraints
        // The new notification system uses content_id to link notifications to discoveries
        // When a discovery is deleted, related notifications will be cleaned up automatically
    }
    
    // MARK: - Block Filtering
    
    /// Filter out discoveries from users that the current user has blocked
    private func filterBlockedUsers(from discoveries: [Discovery], currentUserId: UUID) async -> [Discovery] {
        var filteredDiscoveries = discoveries
        
        // Get all users that the current user has blocked
        do {
            let blockedProfiles = try await BlockService.shared.getBlockedUsers(for: currentUserId)
            let blockedUserIds = Set(blockedProfiles.compactMap { UUID(uuidString: $0.id) })
            
            // Filter out discoveries from blocked users
            filteredDiscoveries = discoveries.filter { discovery in
                guard let discoveryUserId = UUID(uuidString: discovery.userId) else { return true }
                return !blockedUserIds.contains(discoveryUserId)
            }
        } catch {
            print("[DiscoveryService] Error filtering blocked users: \(error)")
            // If filtering fails, return original discoveries
            return discoveries
        }
        
        return filteredDiscoveries
    }
    
    // MARK: - Swift-based Notification Helpers
    
    private func sendLikeNotification(discoveryId: String, from likerId: String) async {
        do {
            // Get discovery details
            let discovery: [Discovery] = try await client.database
                .from("discoveries")
                .select()
                .eq("id", value: discoveryId)
                .execute()
                .value
            
            guard let discoveryData = discovery.first else {
                return
            }
            
            // Don't send notification if liking own discovery
            if discoveryData.userId == likerId {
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
                to: discoveryData.userId,
                from: likerName,
                contentType: "discovery",
                contentId: discoveryId,
                contentTitle: discoveryData.title,
                contentArtist: discoveryData.artist
            )
        } catch {
            print("❌ [DiscoveryService] Error sending like notification: \(error)")
        }
    }
}

// MARK: - Supporting Data Structures

struct DiscoveryLike: Codable {
    let id: UUID
    let userId: UUID
    let discoveryId: UUID
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case discoveryId = "discovery_id"
        case createdAt = "created_at"
    }
} 