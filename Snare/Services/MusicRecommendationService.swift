import Foundation

@MainActor
class MusicRecommendationService: ObservableObject {
    static let shared = MusicRecommendationService()
    
    private let musicService = MusicService.shared
    private let musicServiceManager = MusicServiceManager.shared
    private let seenSongs = SeenSongsService.shared
    private let supabaseService = SupabaseService.shared
    
    private init() {}
    
    // MARK: - Public Methods
    
    /// Get comprehensive music recommendations using multiple strategies
    func getRecommendations(limit: Int = 20) async throws -> [Song] {
        var allRecommendations: [Song] = []
        
        // Strategy 1: Platform-specific recommendations (most personalized)
        let platformRecs = try await getPlatformRecommendations(limit: limit / 2)
        allRecommendations.append(contentsOf: platformRecs)
        
        // Strategy 2: Discover Weekly style recommendations (new music discovery)
        let discoverRecs = try await getDiscoverWeeklyStyleRecommendations(limit: limit / 3)
        allRecommendations.append(contentsOf: discoverRecs)
        
        // Strategy 3: Genre exploration (expand musical horizons)
        let genreRecs = try await getGenreExplorationRecommendations(limit: limit / 4)
        allRecommendations.append(contentsOf: genreRecs)
        
        // Strategy 4: Fallback to trending/new releases
        if allRecommendations.count < limit {
            let fallbackRecs = try await getFallbackRecommendations(limit: limit - allRecommendations.count)
            allRecommendations.append(contentsOf: fallbackRecs)
        }
        
        // Remove duplicates
        // Deduplicate by canonical song ID (not by full struct) to avoid duplicates
        var unique: [Song] = []
        var seenIdsSet: Set<UUID> = []
        for song in allRecommendations {
            if !seenIdsSet.contains(song.id) {
                seenIdsSet.insert(song.id)
                unique.append(song)
            }
        }
        
        // Filter out songs the user has already seen in reels or elsewhere
        let seenIds = await seenSongs.fetchSeenSongIds()
        unique.removeAll { seenIds.contains($0.id) }

        // If we have fewer than half the requested amount, augment using user's recently played (personalized)
        if unique.count < limit / 2 {
            do {
                var recent = try await musicServiceManager.getRecentlyPlayed(limit: limit * 2)
                // Dedup and remove seen
                var added: Set<UUID> = Set(unique.map { $0.id })
                recent = recent.filter { s in
                    guard !seenIds.contains(s.id) else { return false }
                    if added.contains(s.id) { return false }
                    added.insert(s.id)
                    return true
                }
                unique.append(contentsOf: recent)
            } catch {
                // ignore
            }
        }
        
        // If everything was filtered out, try trending/new music as a secondary source (still unseen)
        if unique.isEmpty {
            // Try trending RPC first
            do {
                var trending = try await supabaseService.fetchTrendingSongsAsync(genre: nil, limit: limit * 3)
                var added: Set<UUID> = []
                trending = trending.filter { song in
                    guard !seenIds.contains(song.id) else { return false }
                    if added.contains(song.id) { return false }
                    added.insert(song.id)
                    return true
                }
                if !trending.isEmpty {
                    return Array(trending.shuffled().prefix(limit))
                }
            } catch {
                // Ignore and try DB fallback next
            }
            // DB fallback: pull recent catalog songs and filter by unseen
            do {
                let dbSongs: [Song] = try await supabaseService.client.database
                    .from("songs")
                    .select()
                    .order("created_at", ascending: false)
                    .limit(limit * 4)
                    .execute()
                    .value
                var added: Set<UUID> = []
                let unseen = dbSongs.filter { song in
                    guard !seenIds.contains(song.id) else { return false }
                    if added.contains(song.id) { return false }
                    added.insert(song.id)
                    return true
                }
                if !unseen.isEmpty {
                    return Array(unseen.shuffled().prefix(limit))
                }
            } catch {
                // ignore
            }
            // Final offline fallback: bundled sample songs so it never returns empty
            let samples = SampleContent.sampleSongs
            let filtered = samples.filter { !seenIds.contains($0.id) }
            if !filtered.isEmpty { return Array(filtered.shuffled().prefix(limit)) }
            return Array(samples.shuffled().prefix(limit))
        }
        // Shuffle for variety and cap to limit
        return Array(unique.shuffled().prefix(limit))
    }
    
    // MARK: - Private Methods
    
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
        
        // For now, use platform recommendations as the base for discovery
        // In a full implementation, this would analyze user listening patterns
        if musicServiceManager.isConnected(to: .spotify) {
            do {
                let spotifyRecs = try await musicServiceManager.spotifyService.getRecommendations()
                songs.append(contentsOf: spotifyRecs.prefix(limit / 2))
            } catch {
                print("Spotify discovery recommendations failed: \(error)")
            }
        }
        
        // Add some variety with genre exploration
        let genreSongs = try await getGenreExplorationRecommendations(limit: limit / 2)
        songs.append(contentsOf: genreSongs)
        
        return Array(songs.shuffled().prefix(limit))
    }
    
    /// Get genre exploration recommendations to expand musical horizons
    private func getGenreExplorationRecommendations(limit: Int) async throws -> [Song] {
        var songs: [Song] = []
        
        // For now, return popular songs from different genres to expand horizons
        // In a full implementation, this would analyze user preferences and suggest related genres
        
        // Try to get some variety from Spotify
        if musicServiceManager.isConnected(to: .spotify) {
            do {
                let spotifyRecs = try await musicServiceManager.spotifyService.getRecommendations()
                // Take some songs from the middle of the list for variety
                let varietySongs = Array(spotifyRecs.dropFirst(5).prefix(limit / 2))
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


