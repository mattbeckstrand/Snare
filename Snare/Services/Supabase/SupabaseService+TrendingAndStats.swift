import Foundation

// MARK: - Stats Types

public struct SongStats {
    let reviewCount: Int
    let listenCount: Int
    let shareCount: Int
    let averageRating: Double
    let ratingDistribution: [Double: Int] // [rating: count]
}

public struct SongCount {
    let song: Song
    let count: Int
}

// MARK: - Trending & Stats

extension SupabaseService {

    // MARK: - Trending

    func fetchTrendingSongsAsync(genre: String? = nil, limit: Int = 20) async throws -> [Song] {
        let urlString = "\(supabaseUrl)/rest/v1/rpc/get_trending_songs"
        var body: [String: Any] = ["limit": limit]

        if let genre = genre {
            body["genre"] = genre
        }

        guard let url = URL(string: urlString) else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([Song].self, from: data)
    }

    func fetchTrendingGenres() async throws -> [Genre] {
        // ... existing implementation ...
        return []
    }

    // MARK: - Popular Songs (Weekly)

    /// Fetch songs with the most plays during the last 7×24 h **via RPC**
    /// Uses `get_top_songs_rolling_week` which does the aggregation in PostgreSQL.
    func fetchMostListenedSongsThisWeek(limit: Int = 10) async throws -> [SongCount] {
        struct RPCParams: Encodable { let p_limit: Int }
        struct RPCRow: Decodable { let song_id: UUID; let play_count: Int }

        let rows: [RPCRow] = try await client
            .rpc("get_top_songs_rolling_week", params: RPCParams(p_limit: limit))
            .execute()
            .value

        guard !rows.isEmpty else { return [] }

        // Fetch Song records and build lookup
        let songIds = rows.map { $0.song_id.uuidString }
        let songs = try await fetchSongsByIds(ids: songIds)
        let songLookup = Dictionary(uniqueKeysWithValues: songs.map { ($0.id, $0) })

        // Preserve RPC ordering
        let songCounts: [SongCount] = rows.compactMap { row in
            guard let song = songLookup[row.song_id] else { return nil }
            return SongCount(song: song, count: row.play_count)
        }

        return songCounts
    }

    /// Fetch songs with the most reviews this week
    func fetchMostReviewedSongsThisWeek(limit: Int = 10) async throws -> [SongCount] {

        // Calendar week start in UTC for reviews
        var utcCalendarReview = Calendar(identifier: .gregorian)
        utcCalendarReview.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let startOfWeekUTCReview = utcCalendarReview.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()

        let response: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("item_type", value: "song")
            .gte("created_at", value: startOfWeekUTCReview)
            .execute()
            .value

        // Filter to only reviews (has rating or review text) and exclude discovery shares
        let reviewsOnly = response.filter { $0.hasAnyReviewSignal && !$0.isDiscoveryShare }

        // Aggregate by song and count reviews
        var songReviewCounts: [String: (songId: String, reviewCount: Int)] = [:]

        for review in reviewsOnly {
            let songId = review.itemId

            if let existing = songReviewCounts[songId] {
                songReviewCounts[songId] = (songId: existing.songId, reviewCount: existing.reviewCount + 1)
            } else {
                songReviewCounts[songId] = (songId: songId, reviewCount: 1)
            }
        }

        // Sort by review count and get song IDs
        let topSongIds = Array(songReviewCounts.values
            .sorted { $0.reviewCount > $1.reviewCount }
            .prefix(limit)
            .map { $0.songId })

        // Fetch the actual songs
        if topSongIds.isEmpty {
            return []
        }

        let songs: [Song] = try await fetchSongsByIds(ids: topSongIds)

        // Preserve the review-count ordering
        // Build a lookup of song ID -> review count (using the earlier aggregation)
        var reviewCountLookup: [String: Int] = [:]
        for (songId, tuple) in songReviewCounts {
            reviewCountLookup[songId] = tuple.reviewCount
        }

        let sortedSongs = songs.sorted { first, second in
            let firstCount = reviewCountLookup[first.id.uuidString] ?? 0
            let secondCount = reviewCountLookup[second.id.uuidString] ?? 0
            return firstCount > secondCount
        }

        let songCounts = sortedSongs.map { song in
            SongCount(song: song, count: reviewCountLookup[song.id.uuidString] ?? 0)
        }
        return songCounts
    }

    /// Fetch the most liked review of this week
    func fetchMostLikedReviewThisWeek() async throws -> MostLikedReview? {

        let startOfWeek = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()

        let response: [UserFavorite] = try await client.database
            .from("reviews")
            .select("*, user:profiles!user_id(*)")
            .eq("item_type", value: "song")
            .gte("created_at", value: startOfWeek)
            .execute()
            .value

        // Filter to only reviews with content and exclude discovery shares
        let reviewsWithContent = response.filter { $0.hasMeaningfulContent && !$0.isDiscoveryShare }

        // For now, just return the first review as a placeholder
        // In the future, you might want to implement a like system
        if let firstReview = reviewsWithContent.first {
            // Fetch the song details
            let songId = firstReview.itemId
            let songs: [Song] = try await fetchSongsByIds(ids: [songId])

            if let song = songs.first {
                let mostLikedReview = MostLikedReview(
                    review: firstReview,
                    song: song,
                    likeCount: 1 // Placeholder
                )
                return mostLikedReview
            }
        }

        return nil
    }

    // MARK: - Friends Who Listened/Reviewed

    /// Fetch friends who listened to specific songs within a time window
    /// - Parameters:
    ///   - songIds: Array of song UUIDs to check
    ///   - timeWindow: Time window in hours (24 for day, 168 for week)
    /// - Returns: Dictionary mapping song IDs to arrays of friends who listened
    func fetchFriendsWhoListenedToSongs(_ songIds: [UUID], timeWindow: Int) async throws -> [UUID: [Profile]] {
        guard !songIds.isEmpty else { return [:] }

        guard let currentUser = authService.session?.user else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }


        // Calculate time threshold
        let timeThreshold = Date().addingTimeInterval(-Double(timeWindow * 3600))

        // First, get the users that the current user is following
        let followingRelationships: [UserRelationship] = try await client.database
            .from("user_relationships")
            .select()
            .eq("follower_id", value: currentUser.id.uuidString)
            .eq("status", value: "following")
            .execute()
            .value

        let followingUserIds = followingRelationships.map { $0.followingId }

        guard !followingUserIds.isEmpty else {
            return [:]
        }

        // Get listening history for these users for the specified songs within the time window
        let listeningHistory: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, user:profiles!user_id(*)")
            .in("user_id", values: followingUserIds.map { $0.uuidString })
            .in("song_id", values: songIds.map { $0.uuidString })
            .gte("timestamp", value: timeThreshold)
            .execute()
            .value

        // Group by song ID and filter by privacy settings
        var result: [UUID: [Profile]] = [:]

        for entry in listeningHistory {
            guard let user = entry.user else { continue }

            // Check privacy settings - only respect show_listening_activity
            if let privacySettings = user.privacy_settings,
               !(privacySettings.show_listening_activity ?? true) {
                continue
            }

            let songId = entry.songId
            if result[songId] == nil {
                result[songId] = []
            }

            // Avoid duplicates
            if !(result[songId]?.contains(where: { $0.id == user.id }) ?? true) {
                result[songId]?.append(user)
            }
        }

        return result
    }

    /// Fetch followed users who have reviewed (or rated) the given songs within a time window
    /// - Parameters:
    ///   - songIds: song UUIDs to inspect
    ///   - timeWindow: hours back from now (e.g. 24 for daily)
    /// - Returns: [songId: [Profile]]
    func fetchFriendsWhoReviewedSongs(_ songIds: [UUID], timeWindow: Int) async throws -> [UUID: [Profile]] {
        guard !songIds.isEmpty else { return [:] }
        guard let currentUser = authService.session?.user else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }


        // Who do I follow?
        let followingRelationships: [UserRelationship] = try await client.database
            .from("user_relationships")
            .select()
            .eq("follower_id", value: currentUser.id.uuidString)
            .eq("status", value: "following")
            .execute()
            .value

        let followingUserIds = followingRelationships.map { $0.followingId }
        guard !followingUserIds.isEmpty else { return [:] }

        // Time threshold
        let timeThreshold = Date().addingTimeInterval(-Double(timeWindow * 3600))

        // Fetch reviews (user_favorites) joined with profiles
        let favorites: [UserFavorite] = try await client.database
            .from("reviews")
            .select("*, user:profiles!user_id(*)")
            .in("user_id", values: followingUserIds)
            .in("item_id", values: songIds.map { $0.uuidString })
            .eq("item_type", value: "song")
            .gte("created_at", value: timeThreshold)
            .execute()
            .value

        var result: [UUID: [Profile]] = [:]
        for fav in favorites {
            // Must have review text or rating
            guard fav.hasMeaningfulContent else { continue }
            guard let user = fav.user else { continue }
            // Respect privacy (same as listening)
            if let privacy = user.privacy_settings, !(privacy.show_listening_activity ?? true) {
                continue
            }

            // Find the corresponding UUID from the original songIds parameter
            guard let songId = songIds.first(where: { $0.uuidString == fav.itemId }) else { continue }

            if result[songId] == nil { result[songId] = [] }
            if !(result[songId]?.contains { $0.id == user.id } ?? true) {
                result[songId]?.append(user)
            }
        }

        return result
    }

    // MARK: - Song Stats API

    func fetchSongStats(songId: UUID) async throws -> SongStats {

        // Fetch reviews/ratings from reviews
        let reviews: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("item_type", value: "song")
            .eq("item_id", value: songId.uuidString)
            .execute()
            .value

        // Calculate review stats
        let reviewCount = reviews.count
        var ratingSum: Double = 0
        var ratingCount = 0
        var ratingDistribution: [Double: Int] = [:]

        for review in reviews {
            if let rating = review.rating, rating > 0 {
                ratingSum += rating
                ratingCount += 1
                ratingDistribution[rating, default: 0] += 1
            }
        }

        let averageRating = ratingCount > 0 ? Double(ratingSum) / Double(ratingCount) : 0.0

        // Fetch complete listening history for the song (no date filter)
        let history: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select()
            .eq("song_id", value: songId.uuidString)
            .execute()
            .value

        // Calculate listen and share counts
        // Listen count should include every play (any shareType) so it aligns with top-song stats.
        let listenCount = history.count
        let shareCount = history.filter { $0.isPromoted }.count


        return SongStats(
            reviewCount: reviewCount,
            listenCount: listenCount,
            shareCount: shareCount,
            averageRating: averageRating,
            ratingDistribution: ratingDistribution
        )
    }

    // MARK: - Listeners

    /// Fetch a list of users who have listened to a song recently.
    /// - Parameters:
    ///   - songId: The song UUID.
    ///   - limit: Maximum number of listening history rows to inspect. Defaults to 50.
    /// - Returns: An array of unique `Profile`s who listened, most recent first.
    func fetchListenersForSong(songId: UUID, limit: Int = 50) async throws -> [Profile] {

        // Query listening_history joined with profiles
        let history: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, user:profiles!user_id(*)")
            .eq("song_id", value: songId.uuidString)
            .order("timestamp", ascending: false)
            .limit(limit)
            .execute()
            .value

        // Extract unique profiles while preserving order
        var seenIds = Set<String>()
        var listeners: [Profile] = []
        for entry in history {
            if let user = entry.user, !seenIds.contains(user.id) {
                seenIds.insert(user.id)
                listeners.append(user)
            }
        }

        // Filter out users who have blocked the current user
        let filteredListeners = await filterUsersWhoBlockedMe(from: listeners)

        return filteredListeners
    }

    /// Fetch a list of users who have listened to any song by the given artist recently.
    /// - Parameters:
    ///   - artistName: The artist name (case-insensitive, substring match).
    ///   - limit: Maximum number of listening history rows to inspect (default 100).
    /// - Returns: Unique `Profile`s who listened, most-recent first.
    func fetchListenersForArtist(artistName: String, limit: Int = 100) async throws -> [Profile] {
        // Simplified: use RPC which handles query and de-duplication server-side
        struct RPCParams: Encodable { let p_artist: String; let p_limit: Int }
        let listeners: [Profile] = try await client
            .rpc("artist_recent_listeners", params: RPCParams(p_artist: artistName, p_limit: limit))
            .execute()
            .value

        // Filter out users who have blocked the current user
        let filteredListeners = await filterUsersWhoBlockedMe(from: listeners)

        return filteredListeners
    }

    /// Fetch a list of users who have listened to an album recently.
    /// - Parameters:
    ///   - albumId: Album UUID.
    ///   - limit: Max users to return.
    func fetchListenersForAlbum(albumTitle: String, albumArtist: String, limit: Int = 100) async throws -> [Profile] {
        struct RPCParams: Encodable { let p_album: String; let p_artist: String; let p_limit: Int }
        let listeners: [Profile] = try await client
            .rpc("album_recent_listeners", params: RPCParams(p_album: albumTitle, p_artist: albumArtist, p_limit: limit))
            .execute()
            .value

        // Filter out users who have blocked the current user
        let filteredListeners = await filterUsersWhoBlockedMe(from: listeners)

        return filteredListeners
    }

    // MARK: - Artist Stats

    /// Fetch artist statistics
    /// - Parameter artistName: The name of the artist
    /// - Returns: ArtistStats containing listen count, review count, share count, and rating info
    func fetchArtistStats(artistName: String) async throws -> ArtistStats {

        // Fetch reviews/ratings for the artist
        let reviews: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("item_type", value: "artist")
            .eq("item_id", value: artistName)
            .execute()
            .value

        // Calculate review stats
        let reviewCount = reviews.count
        var ratingSum: Double = 0
        var ratingCount = 0
        var ratingDistribution: [Double: Int] = [:]

        for review in reviews {
            if let rating = review.rating, rating > 0 {
                ratingSum += rating
                ratingCount += 1
                ratingDistribution[rating, default: 0] += 1
            }
        }

        let averageRating = ratingCount > 0 ? Double(ratingSum) / Double(ratingCount) : 0.0

        // ------ Listen & Share counts via RPC for efficiency ------
        struct ArtistCounts: Decodable { let listen_count: Int; let share_count: Int }
        let rows: [ArtistCounts] = try await client
            .rpc("artist_listen_stats", params: ["p_artist": artistName])
            .execute()
            .value

        let listenCount = rows.first?.listen_count ?? 0
        let shareCount  = rows.first?.share_count ?? 0

        return ArtistStats(
            listenCount: listenCount,
            reviewCount: reviewCount,
            shareCount: shareCount,
            averageRating: averageRating,
            ratingDistribution: ratingDistribution
        )
    }

    // MARK: - Album Stats

    /// Fetch album statistics
    /// - Parameter albumId: The UUID of the album
    /// - Returns: AlbumStats containing listen count, review count, share count, and rating info
    func fetchAlbumStats(albumId: UUID) async throws -> AlbumStats {

        // Fetch reviews/ratings for the album
        let reviews: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("item_type", value: "album")
            .eq("item_id", value: albumId.uuidString)
            .execute()
            .value

        // Calculate review stats
        let reviewCount = reviews.count
        var ratingSum: Double = 0
        var ratingCount = 0
        var ratingDistribution: [Double: Int] = [:]

        for review in reviews {
            if let rating = review.rating, rating > 0 {
                ratingSum += rating
                ratingCount += 1
                ratingDistribution[rating, default: 0] += 1
            }
        }

        let averageRating = ratingCount > 0 ? Double(ratingSum) / Double(ratingCount) : 0.0

        // Retrieve album title & artist from any song that references this album (albums table may not exist)
        let sampleSongs: [Song] = try await client.database
            .from("songs")
            .select()
            .eq("album_id", value: albumId.uuidString)
            .limit(1)
            .execute()
            .value

        guard let sampleSong = sampleSongs.first else {
            throw NSError(domain: "SupabaseService", code: 404, userInfo: [NSLocalizedDescriptionKey: "Album not found via songs"])
        }

        let albumTitle = sampleSong.album
        let albumArtist = sampleSong.artist



        // Use SQL RPC that handles multi-artist comparisons robustly
        let listenCount: Int = try await client
            .rpc("album_listen_count_by_title_artist", params: [
                "p_album":  albumTitle,
                "p_artist": albumArtist
            ])
            .execute()
            .value

        // Optional: share count still computed via history filter (may be optimized later)
        let history: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, song:songs(*)")
            .execute()
            .value

        let albumHistory: [ListeningHistory] = history.compactMap { entry in
            guard let song = entry.song else { return nil }
            let albumMatch = song.album.lowercased() == albumTitle.lowercased()
            let artistToken = albumArtist.lowercased().components(separatedBy: " & ").first ?? albumArtist.lowercased()
            let artistMatch = song.artist.lowercased().contains(artistToken)
            return (albumMatch && artistMatch) ? entry : nil
        }

        let shareCount = albumHistory.filter { $0.isPromoted }.count


        return AlbumStats(
            listenCount: listenCount,
            reviewCount: reviewCount,
            shareCount: shareCount,
            averageRating: averageRating,
            ratingDistribution: ratingDistribution
        )
    }

    // MARK: - Album Stats by Title & Artist

    @MainActor
    func fetchAlbumStats(albumTitle: String, albumArtist: String) async throws -> AlbumStats {
        // Fetch reviews/ratings for the album (by UUID title/artist hash) fallback to title/artist match
        let reviews: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("item_type", value: "album")
            .ilike("title", value: albumTitle)
            .ilike("artist", value: "%\(albumArtist)%")
            .execute()
            .value
        let reviewCount = reviews.count
        var ratingSum: Double = 0
        var ratingCount = 0
        var ratingDistribution: [Double: Int] = [:]
        for review in reviews {
            if let rating = review.rating, rating > 0 {
                ratingSum += rating
                ratingCount += 1
                ratingDistribution[rating, default: 0] += 1
            }
        }
        let averageRating = ratingCount > 0 ? Double(ratingSum) / Double(ratingCount) : 0.0
        // Listen count via RPC
        let listenCount: Int = try await client
            .rpc("album_listen_count_by_title_artist", params: [
                "p_album": albumTitle,
                "p_artist": albumArtist
            ])
            .execute()
            .value
        // Share count (promotions)
        let history: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, song:songs(*)")
            .execute()
            .value
        let token = albumArtist.lowercased().components(separatedBy: " & ").first ?? albumArtist.lowercased()
        let shareCount = history.filter { entry in
            guard let song = entry.song else { return false }
            return song.album.lowercased() == albumTitle.lowercased() && song.artist.lowercased().contains(token) && entry.isPromoted
        }.count


        return AlbumStats(
            listenCount: listenCount,
            reviewCount: reviewCount,
            shareCount: shareCount,
            averageRating: averageRating,
            ratingDistribution: ratingDistribution
        )
    }

    // MARK: - User Content Counts

    /// Get total count of user favorites/reviews
    func getUserFavoriteCount(userId: UUID) async throws -> Int {
        let response = try await client.database
            .from("reviews")
            .select("*", head: true, count: .exact)
            .eq("user_id", value: userId.uuidString)
            .execute()

        return response.count ?? 0
    }

    /// Get total count of user discoveries
    func getUserDiscoveryCount(userId: UUID) async throws -> Int {
        let response = try await client.database
            .from("discoveries")
            .select("*", head: true, count: .exact)
            .eq("user_id", value: userId.uuidString)
            .execute()

        return response.count ?? 0
    }
}
