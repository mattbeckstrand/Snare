import Foundation

@MainActor
class MusicRecommendationService: ObservableObject {
    static let shared = MusicRecommendationService()
    
    private let musicService = MusicService.shared
    private let musicServiceManager = MusicServiceManager.shared
    private let seenSongs = SeenSongsService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private let supabaseService = SupabaseService.shared
    private let relationshipService = RelationshipService.shared
    
    private init() {}

    // Remote-configured parameter accessor with safe default
    private func remoteParam(_ key: String, default defaultValue: Double) -> Double {
        return FeatureFlags.paramDouble(key, default: defaultValue)
    }
    
    // MARK: - Public Methods
    
    /// Get comprehensive music recommendations using multiple strategies
    func getRecommendations(limit: Int = 20) async throws -> [Song] {
        var allRecommendations: [Song] = []
        
        // Priority 0: Server-side personalized user_recommendations if available
        do {
            let userRecs = try await supabaseService.fetchUserRecommendations(limit: limit * 2)
            if !userRecs.isEmpty {
                allRecommendations.append(contentsOf: userRecs)
            }
        } catch {
            // ignore and proceed with client strategies
        }
        
        // Strategy 1: Platform-specific recommendations (most personalized)
        if allRecommendations.count < limit {
            let platformRecs = try await getPlatformRecommendations(limit: max(0, limit - allRecommendations.count))
            allRecommendations.append(contentsOf: platformRecs)
        }
        
        // Strategy 1.5: Friends-affinity recommendations (people you engage with)
        if allRecommendations.count < limit {
            let friendsRecs = await getFriendsAffinityRecommendations(limit: max(4, limit - allRecommendations.count))
            allRecommendations.append(contentsOf: friendsRecs)
        }

        // Strategy 2: Discover Weekly style recommendations (new music discovery)
        if allRecommendations.count < limit {
            let discoverRecs = try await getDiscoverWeeklyStyleRecommendations(limit: max(0, limit - allRecommendations.count))
            allRecommendations.append(contentsOf: discoverRecs)
        }
        
        // Strategy 3: Genre exploration (expand musical horizons)
        if allRecommendations.count < limit {
            let genreRecs = try await getGenreExplorationRecommendations(limit: max(0, limit - allRecommendations.count))
            allRecommendations.append(contentsOf: genreRecs)
        }
        
        // Strategy 4: Fallback to trending/new releases
        if allRecommendations.count < limit {
            let fallbackRecs = try await getFallbackRecommendations(limit: limit - allRecommendations.count)
            allRecommendations.append(contentsOf: fallbackRecs)
        }
        
        // Remove duplicates
        var unique: [Song] = []
        var seenIdsSet: Set<UUID> = []
        for song in allRecommendations {
            if !seenIdsSet.contains(song.id) {
                seenIdsSet.insert(song.id)
                unique.append(song)
            }
        }
        // Log before explicit filtering
        let explicitBefore = unique.reduce(0) { $0 + (( $1.isExplicit ?? false) ? 1 : 0) }
        let cleanBefore = unique.count - explicitBefore
        let pref = UserDefaults.standard.bool(forKey: "showExplicitContent")
        print("[Recs][Explicit][PreFilter] pref=\(pref ? "ON" : "OFF") total=\(unique.count) explicit=\(explicitBefore) clean=\(cleanBefore)")
        // Respect explicit content preference
        let showExplicit = UserDefaults.standard.bool(forKey: "showExplicitContent")
        if showExplicit == false {
            unique.removeAll { ($0.isExplicit ?? false) }
        }
        // Log after explicit filtering
        let explicitAfter = unique.reduce(0) { $0 + (( $1.isExplicit ?? false) ? 1 : 0) }
        let cleanAfter = unique.count - explicitAfter
        print("[Recs][Explicit][PostFilter] pref=\(pref ? "ON" : "OFF") total=\(unique.count) explicit=\(explicitAfter) clean=\(cleanAfter)")
        
        // Filter out songs the user has already seen or listened to
        let seenIds = await seenSongs.fetchSeenSongIds()
        let listenedIds = await listeningHistoryService.fetchListenedSongIds()
        let excludedIds = seenIds.union(listenedIds)
        unique.removeAll { excludedIds.contains($0.id) }

        // If we have fewer than half the requested amount, augment using user's recently played (personalized)
        if unique.count < limit / 2 {
            do {
                var recent = try await UnifiedSongService.shared.getRecentlyPlayed(limit: limit * 2)
                // Dedup and remove seen
                var added: Set<UUID> = Set(unique.map { $0.id })
                recent = recent.filter { s in
                    guard !excludedIds.contains(s.id) else { return false }
                    if added.contains(s.id) { return false }
                    added.insert(s.id)
                    if showExplicit == false, (s.isExplicit ?? false) { return false }
                    return true
                }
                unique.append(contentsOf: recent)
            } catch {
                // ignore
            }
        }
        
        if unique.isEmpty {
            let showExplicit = UserDefaults.standard.bool(forKey: "showExplicitContent")
            // Try trending RPC first

            do {
                var trending = try await supabaseService.fetchTrendingSongsAsync(genre: nil, limit: limit * 4)
                var added: Set<UUID> = []
                trending = trending.filter { song in
                    guard !excludedIds.contains(song.id) else { return false }
                    if added.contains(song.id) { return false }
                    added.insert(song.id)
                    if showExplicit == false, (song.isExplicit ?? false) { return false }
                    return true
                }
                if !trending.isEmpty {
                    return Array(trending.shuffled().prefix(limit))
                }
            } catch {
            }
            do {
                let dbSongsNewest: [Song] = try await supabaseService.client.database
                    .from("songs")
                    .select()
                    .order("created_at", ascending: false)
                    .limit(limit * 8)
                    .execute()
                    .value
                var addedNewest: Set<UUID> = []
                let unseenNewest = dbSongsNewest.filter { song in
                    guard !excludedIds.contains(song.id) else { return false }
                    if addedNewest.contains(song.id) { return false }
                    addedNewest.insert(song.id)
                    if showExplicit == false, (song.isExplicit ?? false) { return false }
                    return true
                }
                if !unseenNewest.isEmpty {
                    return Array(unseenNewest.shuffled().prefix(limit))
                }
                let dbSongsBroader: [Song] = try await supabaseService.client.database
                    .from("songs")
                    .select()
                    .limit(limit * 20)
                    .execute()
                    .value
                var addedBroader: Set<UUID> = []
                let unseenBroader = dbSongsBroader.filter { song in
                    guard !excludedIds.contains(song.id) else { return false }
                    if addedBroader.contains(song.id) { return false }
                    addedBroader.insert(song.id)
                    if showExplicit == false, (song.isExplicit ?? false) { return false }
                    return true
                }
                if !unseenBroader.isEmpty {
                    return Array(unseenBroader.shuffled().prefix(limit))
                }
            } catch {
            }
            // Final fallback: return whatever we have (may be empty) to avoid using bundled samples
            return []
        }
        return Array(unique.shuffled().prefix(limit))
    }

    /// Reels-focused recommendations blended from server RPCs and friend affinity.
    /// Strongly prioritize similar-taste and artist-neighbor SQL, then mix in friends and platform recs.
    func getReelsRecommendations(limit: Int = 40) async throws -> [Song] {
        var candidateScores: [UUID: Double] = [:]
        var candidateSongs: [UUID: Song] = [:]

        // Respect explicit content preference
        let showExplicit = UserDefaults.standard.bool(forKey: "showExplicitContent")

        // Build exclusion set (seen + listened)
        let seenIds = await seenSongs.fetchSeenSongIds()
        let listenedIds = await listeningHistoryService.fetchListenedSongIds()
        let excludedIds = seenIds.union(listenedIds)

        // Fetch sources in parallel
        async let artistNeighborTask: [Song] = {
            do { return try await supabaseService.fetchArtistNeighborRecommendations(limit: limit * 2) } catch { return [] }
        }()
        async let similarTasteTask: [Song] = {
            do { return try await supabaseService.fetchSimilarTasteRecommendations(limit: limit * 2) } catch { return [] }
        }()
        async let friendsTask: [Song] = {
            await getFriendsAffinityRecommendations(limit: max(10, limit / 2))
        }()
        async let platformTask: [Song] = {
            do { return try await getPlatformRecommendations(limit: max(8, limit / 3)) } catch { return [] }
        }()

        let (artistNeighbors, similarTaste, friends, platform) = await (artistNeighborTask, similarTasteTask, friendsTask, platformTask)

        // Remote-configured weights
        let weightArtistNeighbors = remoteParam("rec.reels.weight_artist_neighbors", default: 1.0)
        let weightSimilarTaste = remoteParam("rec.reels.weight_similar_taste", default: 0.85)
        let weightFriendsAffinity = remoteParam("rec.reels.weight_friends_affinity", default: 0.7)
        let weightPlatform = remoteParam("rec.reels.weight_platform", default: 0.45)
        let friendsRepeatBonusPerExtra = remoteParam("rec.reels.friend_repeat_bonus_per_extra", default: 0.1)

        // Helper to consider a song with score and optional multiplier
        func consider(_ songs: [Song], base: Double, reason: String, multiplier: Double = 1.0) {
            for s in songs {
                // Filter explicit if disabled and filter excluded
                if !showExplicit, (s.isExplicit ?? false) { continue }
                if excludedIds.contains(s.id) { continue }
                if candidateSongs[s.id] == nil { candidateSongs[s.id] = s }
                candidateScores[s.id, default: 0.0] += base * multiplier
            }
        }

        // Weighting: neighbors > similar-taste > friends > platform
        consider(artistNeighbors, base: weightArtistNeighbors, reason: "artist_neighbors")
        consider(similarTaste, base: weightSimilarTaste, reason: "similar_taste")
        // Slightly boost songs appearing multiple times in friends list (due to different sources)
        let friendCounts: [UUID: Int] = {
            var counts: [UUID: Int] = [:]
            for s in friends { counts[s.id, default: 0] += 1 }
            return counts
        }()
        for s in friends {
            let mult = 1.0 + friendsRepeatBonusPerExtra * Double(max(0, (friendCounts[s.id] ?? 1) - 1))
            consider([s], base: weightFriendsAffinity, reason: "friends_affinity", multiplier: mult)
        }
        consider(platform, base: weightPlatform, reason: "platform")

        // Sort by score desc, then recent created_at if available via fallback sort
        var ranked: [Song] = candidateSongs.values.map { $0 }
        ranked.sort { (a, b) -> Bool in
            let sa = candidateScores[a.id] ?? 0
            let sb = candidateScores[b.id] ?? 0
            if sa == sb {
                // Prefer more recent additions in DB if scores tie
                return (a.createdAt) > (b.createdAt)
            }
            return sa > sb
        }

        // Cap and return
        if ranked.count > limit { ranked = Array(ranked.prefix(limit)) }
        return ranked
    }
    
    // MARK: - Private Methods
    
    /// Pull songs from friends you interact with the most (DMs, likes, comments, follows)
    /// Prioritizes their recent listening history and reviews, filtered by unseen/unlistened.
    private func getFriendsAffinityRecommendations(limit: Int) async -> [Song] {
        var results: [Song] = []
        var addedIds: Set<UUID> = []
        
        // 1) Build an affinity list of friend user IDs
        let affinity = await buildFriendAffinity()
        guard !affinity.isEmpty else { return [] }
        
        // 2) Get exclusion set once
        let seenIds = await seenSongs.fetchSeenSongIds()
        let listenedIds = await listeningHistoryService.fetchListenedSongIds()
        let excluded = seenIds.union(listenedIds)
        
        // 3) For each friend by descending affinity, pull their recent listening and reviews
        for (friendId, _) in affinity.prefix(25) {
            // Recent listening history for friend
            if let friendUUID = UUID(uuidString: friendId) {
                if let friendRecent = try? await supabaseService.fetchListeningHistory(userId: friendUUID, limit: 25) {
                    for entry in friendRecent {
                        if let song = entry.song, !excluded.contains(song.id), !addedIds.contains(song.id) {
                            results.append(song)
                            addedIds.insert(song.id)
                            if results.count >= limit { return results }
                        }
                    }
                }
            }
            
            // Friend’s recent reviews (fallback content)
            do {
                let reviews: [UserFavorite] = try await supabaseService.client.database
                    .from("reviews")
                    .select("*, song:songs(*)")
                    .eq("user_id", value: friendId)
                    .order("created_at", ascending: false)
                    .limit(20)
                    .execute()
                    .value
                for review in reviews {
                    if let song = review.song, !excluded.contains(song.id), !addedIds.contains(song.id) {
                        results.append(song)
                        addedIds.insert(song.id)
                        if results.count >= limit { return results }
                    }
                }
            } catch {
                // ignore per-friend failure
            }
        }
        
        return results
    }

    /// Compute an affinity map of friend user IDs -> score using follows + messaging recency
    private func buildFriendAffinity() async -> [(String, Double)] {
        var scoreByUserId: [String: Double] = [:]
        // Base: users you follow
        do {
            if let me = try? await supabaseService.client.auth.user().id {
                let following = try await relationshipService.fetchFollowing(for: me)
                // Seed with a base follow score
                for p in following { scoreByUserId[p.id, default: 0] += 1.0 }
                
                // Try to boost by recent DM recency via conversations model (best-effort)
                // Pull the most recent conversations and add the other participant with decay by time
                do {
                    let convos: [Conversation] = try await supabaseService.client.database
                        .from("conversations")
                        .select()
                        .order("updated_at", ascending: false)
                        .limit(30)
                        .execute()
                        .value
                    let myLower = me.uuidString.lowercased()
                    let now = Date()
                    for convo in convos {
                        let other = convo.participantIds.first { $0.lowercased() != myLower }
                        guard let otherId = other else { continue }
                        // Time-decay weight: 1.0 within 1 day, 0.5 within 7 days, 0.2 otherwise
                        let dt = now.timeIntervalSince(convo.updatedAt)
                        let weight: Double = dt < 86_400 ? 1.0 : (dt < 604_800 ? 0.5 : 0.2)
                        scoreByUserId[otherId, default: 0] += weight
                    }
                } catch {
                    // ignore DM affinity if unavailable
                }
                
                // Optionally, boost by recent comment likes/mentions in future
            }
        } catch {
            // ignore
        }
        
        // Sort by score desc
        let sorted = scoreByUserId.sorted { $0.value > $1.value }
        return sorted
    }

    private func getPlatformRecommendations(limit: Int) async throws -> [Song] {
        var songs: [Song] = []
        
        // Get Spotify recommendations if connected
        if musicServiceManager.isConnected(to: .spotify) {
            do {
                let spotifyRecs = try await musicServiceManager.spotifyService.getRecommendations()
                songs.append(contentsOf: spotifyRecs.prefix(limit / 2))
            } catch {
                print("Spotify recommendations failed: \(error)")
            }
        }
        
        // Get Apple Music recommendations if connected
        if songs.count < limit && musicServiceManager.isConnected(to: .appleMusic) {
            do {
                let appleMusicRecs = try await getAppleMusicFallbackRecommendations(limit: limit - songs.count)
                songs.append(contentsOf: appleMusicRecs)
            } catch {
                print("Apple Music recommendations failed: \(error)")
            }
        }
        
        return songs
    }
    
    private func getAppleMusicFallbackRecommendations(limit: Int) async throws -> [Song] {
        // Since Apple Music doesn't have a direct recommendations API,
        // we'll use recently played and top charts as a fallback
        let recentSongs = try await musicServiceManager.appleMusicService.getRecentlyPlayed(limit: limit)
        return recentSongs
    }
    
    private func getCollaborativeRecommendations(limit: Int) async throws -> [Song] {
        // This would analyze what other users with similar tastes have favorited
        // For now, return an empty array - this would need database implementation
        return []
    }
    
    private func getPopularContentRecommendations(limit: Int) async throws -> [Song] {
        // Get songs that have been favorited by many users
        // This would need database implementation
        return []
    }
    
    private func getGenreBasedRecommendations(limit: Int) async throws -> [Song] {
        // Get recommendations based on user's preferred genres
        // This would need database implementation
        return []
    }
    
    /// Get Discover Weekly style recommendations - new music discovery
    private func getDiscoverWeeklyStyleRecommendations(limit: Int) async throws -> [Song] {
        var songs: [Song] = []
        let platformShare = FeatureFlags.paramDouble("rec.discovery.platform_share", default: 0.5)
        let platformCount = Int(Double(limit) * max(0.0, min(platformShare, 1.0)))
        
        // For now, use platform recommendations as the base for discovery
        // In a full implementation, this would analyze user listening patterns
        if musicServiceManager.isConnected(to: .spotify) {
            do {
                let spotifyRecs = try await musicServiceManager.spotifyService.getRecommendations()
                songs.append(contentsOf: spotifyRecs.prefix(max(0, platformCount)))
            } catch {
                print("Spotify discovery recommendations failed: \(error)")
            }
        }
        
        // Add some variety with genre exploration
        let genreSongs = try await getGenreExplorationRecommendations(limit: max(0, limit - songs.count))
        songs.append(contentsOf: genreSongs)
        
        return Array(songs.shuffled().prefix(limit))
    }
    
    /// Get genre exploration recommendations to expand musical horizons
    private func getGenreExplorationRecommendations(limit: Int) async throws -> [Song] {
        var songs: [Song] = []
        let varietyOffset = Int(FeatureFlags.paramDouble("rec.genre.variety_offset", default: 5))
        
        // For now, return popular songs from different genres to expand horizons
        // In a full implementation, this would analyze user preferences and suggest related genres
        
        // Try to get some variety from Spotify
        if musicServiceManager.isConnected(to: .spotify) {
            do {
                let spotifyRecs = try await musicServiceManager.spotifyService.getRecommendations()
                // Take some songs from the middle of the list for variety
                let varietySongs = Array(spotifyRecs.dropFirst(max(0, varietyOffset)).prefix(max(0, limit / 2)))
                songs.append(contentsOf: varietySongs)
            } catch {
                print("Spotify genre exploration failed: \(error)")
            }
        }
        
        // If we don't have enough songs, add some sample recommendations
        if songs.count < limit {
            let remainingCount = limit - songs.count
            // This would be replaced with actual genre-based recommendations
            print("Would add \(remainingCount) genre exploration songs")
        }
        
        return Array(songs.shuffled().prefix(limit))
    }
    
    // MARK: - Helper Methods for New Recommendations
    
    private func getSimilarArtists(artist: String, limit: Int) async throws -> [String] {
        // This would use Spotify's similar artists API
        // For now, return some related artists based on common patterns
        let relatedArtists: [String: [String]] = [
            "taylor swift": ["lorde", "lana del rey", "halsey"],
            "drake": ["travis scott", "j. cole", "kendrick lamar"],
            "the weeknd": ["post malone", "bruno mars", "justin timberlake"],
            "beyoncé": ["rihanna", "alicia keys", "janet jackson"],
            "coldplay": ["u2", "radiohead", "muse"],
            "ed sheeran": ["james bay", "passenger", "ben howard"]
        ]
        
        let lowerArtist = artist.lowercased()
        if let related = relatedArtists[lowerArtist] {
            return Array(related.prefix(limit))
        }
        
        // Fallback: return some popular artists in similar style
        return ["artist1", "artist2", "artist3"].prefix(limit).map { $0 }
    }
    
    private func getArtistTopSongs(artist: String, limit: Int) async throws -> [Song] {
        // This would fetch top songs from the artist
        // For now, return sample songs
        return []
    }
    
    private func getTrendingSongsInGenre(genre: String, limit: Int) async throws -> [Song] {
        // This would fetch trending songs in a specific genre
        // For now, return sample songs
        return []
    }
    
    private func getSongsInGenre(genre: String, limit: Int) async throws -> [Song] {
        // This would fetch songs in a specific genre
        // For now, return sample songs
        return []
    }
    
    /// Get recommendations based on a specific song (for "similar to this" functionality)
    func getSimilarSongs(to song: Song, limit: Int = 10) async throws -> [Song] {
        var similarSongs: [Song] = []
        
        // Try to get similar tracks from Spotify
        if let spotifyId = song.spotifyId, !spotifyId.isEmpty,
           musicServiceManager.isConnected(to: .spotify) {
            do {
                let similar = try await getSpotifySimilarTracks(trackId: spotifyId, limit: limit)
                similarSongs.append(contentsOf: similar)
            } catch {
                print("Failed to get Spotify similar tracks: \(error)")
            }
        }
        
        // If we don't have enough, try Apple Music
        if similarSongs.count < limit && musicServiceManager.isConnected(to: .appleMusic) {
            do {
                let similar = try await getAppleMusicSimilarTracks(to: song, limit: limit - similarSongs.count)
                similarSongs.append(contentsOf: similar)
            } catch {
                print("Failed to get Apple Music similar tracks: \(error)")
            }
        }
        
        return Array(similarSongs.prefix(limit))
    }
    
    private func getSpotifySimilarTracks(trackId: String, limit: Int) async throws -> [Song] {
        // Use the existing Spotify service method for recommendations
        return try await musicServiceManager.spotifyService.getRecommendations()
    }
    
    private func getAppleMusicSimilarTracks(to song: Song, limit: Int) async throws -> [Song] {
        // Search for similar songs based on artist and genre
        let searchQuery = "\(song.artist) \(song.genre ?? "pop")"
        let searchResults = try await musicServiceManager.appleMusicService.searchSongs(query: searchQuery, limit: limit)
        
        // Filter out the original song and return similar ones
        return searchResults.filter { $0.id != song.id }.prefix(limit).map { $0 }
    }
    
    private func getFallbackRecommendations(limit: Int) async throws -> [Song] {
        // Get trending/new releases as fallback
        var songs: [Song] = []
        
        // Try to get recommendations from Spotify as fallback
        if musicServiceManager.isConnected(to: .spotify) {
            do {
                let spotifyRecs = try await musicServiceManager.spotifyService.getRecommendations()
                songs.append(contentsOf: spotifyRecs.prefix(limit / 2))
            } catch {
                print("Failed to get Spotify fallback recommendations: \(error)")
            }
        }
        
        // Try to get recommendations from Apple Music as fallback
        if songs.count < limit && musicServiceManager.isConnected(to: .appleMusic) {
            do {
                let appleMusicRecs = try await getAppleMusicFallbackRecommendations(limit: limit - songs.count)
                songs.append(contentsOf: appleMusicRecs)
            } catch {
                print("Failed to get Apple Music fallback recommendations: \(error)")
            }
        }
        
        return Array(songs.prefix(limit))
    }
}


