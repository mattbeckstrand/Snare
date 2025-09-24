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
        // Content filtering for discovery messages
        if let message = message, !message.isEmpty {
            let filterResult = ContentFilterService.shared.filterContent(message)
            if !filterResult.isAppropriate {
                throw NSError(domain: "DiscoveryService", code: 400, userInfo: [NSLocalizedDescriptionKey: filterResult.errorMessage ?? "Discovery message contains inappropriate content"])
            }
        }
        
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
            
            // Send notification to discovery author (Swift-based approach like reposts)
            await sendLikeNotification(discoveryId: discoveryId, from: user.id.uuidString)
            
        } catch {
            throw error
        }
    }
    
    /// Unlike a discovery
    func unlikeDiscovery(_ discoveryId: String) async throws {
        guard let user = AuthService.shared.session?.user else {
            throw NSError(domain: "DiscoveryService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        do {
            let result = try await client.database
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
    
    func fetchPopularAlbums(limit: Int = 20, offset: Int = 0) async throws -> [Album] {
        
        // Fetch from both services
        async let spotifyAlbums = try await SpotifyService.shared.fetchPopularAlbums(limit: limit, offset: offset)
        async let appleMusicAlbums = try await AppleMusicService.shared.fetchPopularAlbums(limit: limit)
        
        var allAlbums: [Album] = []
        
        do {
            let spotify = try await spotifyAlbums
            allAlbums.append(contentsOf: spotify)
        } catch {
        }
        
        do {
            let appleMusic = try await appleMusicAlbums
            allAlbums.append(contentsOf: appleMusic)
        } catch {
        }
        
        
        // Remove duplicates and apply offset/limit correctly
        let uniqueAlbums = allAlbums.removingDuplicates { a, b in a.title == b.title && a.artist == b.artist }
        
        // Apply offset and limit correctly
        let startIndex = min(offset, uniqueAlbums.count)
        let endIndex = min(startIndex + limit, uniqueAlbums.count)
        let finalAlbums = startIndex < uniqueAlbums.count ? Array(uniqueAlbums[startIndex..<endIndex]) : []
        
        
        return finalAlbums
    }
    
    // MARK: - Notification Helpers (Deprecated - Now handled by database triggers)
    
    // These functions are no longer needed as notifications are handled by database triggers
    // Keeping for reference but they should not be called
    
    func fetchNewReleases(limit: Int = 20, offset: Int = 0) async throws -> [Album] {
        // Region + week cache lookup first
        let region = Locale.current.region?.identifier.uppercased() ?? "US"
        let weekStart = Self.weekStartForNow()

        if let cached = await SupabaseService.shared.getNewReleasesCache(region: region, weekStart: weekStart), !cached.isEmpty {
            print("[DiscoveryService] Cache HIT for new_releases_cache region=\(region) weekStart=\(weekStart) count=\(cached.count)")
            var albums = cached
            // For Spotify users, map missing spotifyIds
            if PerformanceFeatures.enableSpotifyNewReleasesViaAppleMapping,
               MusicServiceManager.shared.isConnected(to: .spotify) {
                albums = await mapAppleAlbumsToSpotify(albums: albums)
                // Best-effort backfill
                Task { await SupabaseService.shared.upsertNewReleasesCache(region: region, weekStart: weekStart, items: albums) }
            }
            return paginateNewReleases(albums: albums, limit: limit, offset: offset)
        }

        // Cache miss: if user is NOT Apple-authorized, try any-region cached list for the week and return that.
        if !(await AppleMusicAuthService.shared.isAuthorized()) {
            if let anyRegion = await SupabaseService.shared.getAnyRegionNewReleasesCache(weekStart: weekStart), !anyRegion.isEmpty {
                print("[DiscoveryService] Cache MISS for region=\(region) but found ANY-REGION cache with count=\(anyRegion.count)")
                return paginateNewReleases(albums: anyRegion, limit: limit, offset: offset)
            }
            print("[DiscoveryService] Spotify-only user and no cache available. Returning empty list.")
            return []
        }

        // Apple-authorized path: fetch from Apple, then store
        print("[DiscoveryService] Cache MISS for new_releases_cache region=\(region) weekStart=\(weekStart) - fetching from Apple Music")
        var appleAlbums: [Album] = []
        do {
            let fetched = try await AppleMusicService.shared.fetchNewReleases(limit: 100, offset: 0)
            appleAlbums = fetched
            print("[DiscoveryService] Apple Music returned \(appleAlbums.count) albums")
        } catch {
            print("[DiscoveryService] Apple new releases failed: \(error.localizedDescription). Falling back to Spotify.")
        }

        if !appleAlbums.isEmpty {
            var albums = appleAlbums
            if PerformanceFeatures.enableSpotifyNewReleasesViaAppleMapping,
               MusicServiceManager.shared.isConnected(to: .spotify) {
                albums = await mapAppleAlbumsToSpotify(albums: albums)
            }
            // Build the full display list (dedup + 90-day window), before pagination
            let fullDisplayList = prepareFullNewReleasesList(albums: albums)
            // Persist full list so cache includes everything we display (synchronously to guarantee write on Apple user load)
            print("[DiscoveryService] Upserting new_releases_cache for region=\(region) weekStart=\(weekStart) items=\(fullDisplayList.count)")
            await SupabaseService.shared.upsertNewReleasesCache(region: region, weekStart: weekStart, items: fullDisplayList)
            print("[DiscoveryService] Upsert complete for new_releases_cache items=\(fullDisplayList.count)")
            return paginateNewReleases(albums: fullDisplayList, limit: limit, offset: offset)
        }

        // Simpler behavior: if Apple source not available and no cache yet, return empty.
        print("[DiscoveryService] No Apple-sourced new releases available and cache miss. Returning empty list.")
        return []
    }

    private static func weekStartForNow() -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date()
        let weekday = cal.component(.weekday, from: now)
        // Make Monday the start of the week (weekday 2 in Gregorian where 1=Sunday)
        let daysFromMonday = (weekday + 5) % 7
        if let weekStart = cal.date(byAdding: .day, value: -daysFromMonday, to: cal.startOfDay(for: now)) {
            return weekStart
        }
        return cal.startOfDay(for: now)
    }

    private func paginateNewReleases(albums: [Album], limit: Int, offset: Int) -> [Album] {
        let sortedAlbums = prepareFullNewReleasesList(albums: albums)
        let startIndex = min(offset, sortedAlbums.count)
        let endIndex = min(startIndex + limit, sortedAlbums.count)
        let finalAlbums = startIndex < sortedAlbums.count ? Array(sortedAlbums[startIndex..<endIndex]) : []
        return finalAlbums
    }

    /// Returns the full list we intend to display (dedup + 90-day filter, sorted by release date desc)
    private func prepareFullNewReleasesList(albums: [Album]) -> [Album] {
        let uniqueAlbums = albums.removingDuplicates { a, b in
            a.title.lowercased() == b.title.lowercased() && a.artist.lowercased() == b.artist.lowercased()
        }
        let now = Date()
        let within90 = uniqueAlbums.filter { album in
            guard let d = album.releaseDate else { return false }
            let days = Calendar.current.dateComponents([.day], from: d, to: now).day ?? 999
            return days <= 90
        }.sorted { ($0.releaseDate ?? .distantPast) > ($1.releaseDate ?? .distantPast) }
        let sortedAlbums = within90.isEmpty ? uniqueAlbums.sorted { ($0.releaseDate ?? .distantPast) > ($1.releaseDate ?? .distantPast) } : within90
        return sortedAlbums
    }

    // MARK: - Spotify Mapping (Low-lift, global/regional)

    /// Attempts to assign Spotify IDs to Apple-sourced albums using title + artist (+year) search.
    /// Keeps ordering stable and returns the same number of albums.
    private func mapAppleAlbumsToSpotify(albums: [Album]) async -> [Album] {
        if albums.isEmpty { return albums }

        let mapped: [Album] = await withTaskGroup(of: (Int, Album).self) { group in
            for (idx, album) in albums.enumerated() {
                group.addTask {
                    if let sid = await self.resolveSpotifyAlbumId(for: album) {
                        // Merge spotifyId and add Spotify external URL while preserving other fields
                        var external = album.externalUrls ?? [:]
                        external["spotify"] = "https://open.spotify.com/album/\(sid)"
                        let updated = Album(
                            id: album.id,
                            title: album.title,
                            artist: album.artist,
                            artworkUrl: album.artworkUrl,
                            releaseDate: album.releaseDate,
                            totalTracks: album.totalTracks,
                            genres: album.genres,
                            createdAt: album.createdAt,
                            appleMusicId: album.appleMusicId,
                            spotifyId: sid,
                            previewUrl: album.previewUrl,
                            externalUrls: external
                        )
                        return (idx, updated)
                    }
                    return (idx, album)
                }
            }

            var results = Array(albums.enumerated()).map { ($0.offset, $0.element) }
            for await (idx, updated) in group {
                results[idx] = (idx, updated)
            }
            return results.sorted { $0.0 < $1.0 }.map { $0.1 }
        }

        return mapped
    }

    /// Resolve a Spotify album ID for an Apple-sourced album using a conservative match.
    private func resolveSpotifyAlbumId(for album: Album) async -> String? {
        let title = normalizeAlbumTitle(album.title)
        let artist = album.artist
        let year: String? = {
            if let d = album.releaseDate {
                let y = Calendar.current.component(.year, from: d)
                return String(y)
            }
            return nil
        }()

        var query = "album:\(title) artist:\(artist)"
        if let y = year, !y.isEmpty { query += " year:\(y)" }

        guard let candidates = try? await SpotifyService.shared.searchAlbums(query: query, limit: 5),
              !candidates.isEmpty else {
            return nil
        }

        // Score candidates by title match, artist containment, and year match
        let normalizedArtist = artist.lowercased()
        let targetYear = year
        var best: (Album, Int)? = nil
        for c in candidates {
            let cTitle = normalizeAlbumTitle(c.title)
            let titleExact = cTitle == title
            let artistContains = c.artist.lowercased().contains(normalizedArtist)
            var score = 0
            if titleExact { score += 2 }
            if artistContains { score += 1 }
            if let ty = targetYear,
               let cy = c.releaseDate.map({ Calendar.current.component(.year, from: $0) }),
               String(cy) == ty { score += 1 }

            if let cur = best {
                if score > cur.1 { best = (c, score) }
            } else {
                best = (c, score)
            }
        }

        guard let (winner, score) = best,
              score >= 2,
              let sid = winner.spotifyId,
              !sid.isEmpty else {
            return nil
        }
        return sid
    }

    private func normalizeAlbumTitle(_ title: String) -> String {
        let lower = title.lowercased()
        // Remove common suffixes like "(deluxe)", "- deluxe", etc.
        let patterns = [
            " (deluxe)",
            " (expanded)",
            " (deluxe edition)",
            " - deluxe",
            " - expanded",
            " - deluxe edition"
        ]
        var result = lower
        for p in patterns {
            if result.hasSuffix(p) {
                result = String(result.dropLast(p.count))
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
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