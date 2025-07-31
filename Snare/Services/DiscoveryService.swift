import Foundation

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
            throw NSError(domain: "DiscoveryService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        // Convert discoveryId from String to UUID for database compatibility
        guard let discoveryUUID = UUID(uuidString: discoveryId) else {
            throw NSError(domain: "DiscoveryService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid discovery ID format"])
        }
        
        let like = [
            "user_id": user.id.uuidString,
            "discovery_id": discoveryUUID.uuidString
        ]
        
        do {
            let result = try await client.database
                .from("discovery_likes")
                .upsert(like, onConflict: "user_id,discovery_id")
                .execute()
        } catch {
            throw error
        }
        
        // Notification is handled by database trigger
        print("[DEBUG] Discovery like created - notification will be handled by database trigger")
        
        // Remove manual notification creation to prevent duplicates
        // await sendDiscoveryLikeNotification(discoveryId: discoveryId, from: user.id.uuidString)
    }
    
    /// Unlike a discovery
    func unlikeDiscovery(_ discoveryId: String) async throws {
        guard let user = AuthService.shared.session?.user else {
            throw NSError(domain: "DiscoveryService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        do {
            try await client.database
                .from("discovery_likes")
                .delete()
                .eq("user_id", value: user.id.uuidString)
                .eq("discovery_id", value: discoveryId)
                .execute()
        } catch {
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
    
    func fetchPopularAlbums(limit: Int = 20) async throws -> [Album] {
        print("🔄 Starting to fetch popular albums...")
        
        // Fetch from both services
        async let spotifyAlbums = try await SpotifyService.shared.fetchPopularAlbums(limit: limit)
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
        
        // Remove duplicates and limit results
        let uniqueAlbums = allAlbums.removingDuplicates { a, b in a.title == b.title && a.artist == b.artist }
        let finalAlbums = Array(uniqueAlbums.prefix(limit))
        
        print("📋 Final popular albums to show: \(finalAlbums.count)")
        print("✅ Popular albums updated: \(finalAlbums.count) albums")
        
        return finalAlbums
    }
    
    // MARK: - Push Notification Helpers
    
    private func sendDiscoveryLikeNotification(discoveryId: String, from likerId: String) async {
        do {
            // Get discovery details to find the author
            let discovery: [Discovery] = try await client.database
                .from("discoveries")
                .select("id, user_id, item_type, item_id, title, artist, album, message, metadata, created_at")
                .eq("id", value: discoveryId)
                .execute()
                .value
            
            guard let discovery = discovery.first else { 
                print("❌ [DiscoveryService] Discovery not found for ID: \(discoveryId)")
                return 
            }
            
            let authorId = discovery.userId
            print("🔔 [DiscoveryService] Sending like notification to author: \(authorId) for discovery: \(discoveryId)")
            
            let likerName = await getLikerName(userId: likerId)
            
            await SocialNotificationService.shared.sendLikeNotification(
                to: authorId,
                from: likerName,
                likerId: likerId,
                contentType: "discovery",
                contentId: discoveryId
            )
        } catch {
            print("❌ [DiscoveryService] Failed to send discovery like notification: \(error)")
        }
    }
    
    private func getLikerName(userId: String) async -> String {
        do {
            let profile: [Profile] = try await client.database
                .from("profiles")
                .select("id, display_name, username")
                .eq("id", value: userId)
                .execute()
                .value
            
            if let profile = profile.first {
                return profile.displayName ?? profile.username ?? "Someone"
            }
        } catch {
            print("❌ [DiscoveryService] Failed to get liker name: \(error)")
        }
        return "Someone"
    }
    
    func fetchNewReleases(limit: Int = 20) async throws -> [Album] {
        // Debug logs removed
        
        // Fetch from both services
        async let spotifyAlbums = try await SpotifyService.shared.fetchNewReleases(limit: limit)
        async let appleMusicAlbums = try await AppleMusicService.shared.fetchNewReleases(limit: limit)
        
        var allAlbums: [Album] = []
        
        do {
            let spotify = try await spotifyAlbums
            allAlbums.append(contentsOf: spotify)
        } catch {
            // silently ignore
        }
        
        do {
            let appleMusic = try await appleMusicAlbums
            allAlbums.append(contentsOf: appleMusic)
        } catch {
            // silently ignore
        }
        
        // Logs removed
        
        // Remove duplicates and sort by release date
        let uniqueAlbums = allAlbums.removingDuplicates { a, b in a.title.lowercased() == b.title.lowercased() && a.artist.lowercased() == b.artist.lowercased() }
        let sortedAlbums = uniqueAlbums.sorted { 
            ($0.releaseDate ?? Date.distantPast) > ($1.releaseDate ?? Date.distantPast) 
        }
        let finalAlbums = Array(sortedAlbums.prefix(limit))
        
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
        try await NotificationService.shared.deleteNotifications(forReviewId: discoveryId.uuidString)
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