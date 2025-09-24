import Foundation

/// Single entrypoint for all song operations. Cache-first with direct service calls.
actor UnifiedSongService {
    static let shared = UnifiedSongService()
    
    private let cache = CacheService.shared
    
    private init() {}
    
    // MARK: - Public APIs
    
    func fetchSong(id: UUID) async throws -> Song {
        let key = "song:\(id.uuidString)"
        if let cached: Song = cache.load(type: Song.self, for: key, ttl: 5 * 60) {
            print("[UnifiedSongService] fetchSong cache hit: \(id)")
            return cached
        }
        
        let song = try await SupabaseService.shared.fetchSong(id: id)
        cache.save(object: song, for: key)
        print("[UnifiedSongService] fetchSong db fetch: \(id)")
        return song
    }
    
    func fetchSongs(ids: [UUID]) async throws -> [Song] {
        guard !ids.isEmpty else { return [] }
        
        var results: [Song?] = Array(repeating: nil, count: ids.count)
        var missingIds: [UUID] = []
        
        // Check cache for each song
        for (idx, id) in ids.enumerated() {
            let key = "song:\(id.uuidString)"
            if let cached: Song = cache.load(type: Song.self, for: key, ttl: 5 * 60) {
                results[idx] = cached
            } else {
                missingIds.append(id)
            }
        }
        
        // Fetch missing songs from DB
        if !missingIds.isEmpty {
            let fetched = try await SupabaseService.shared.fetchSongsByIdsOrdered(missingIds)
            let fetchedMap = Dictionary(uniqueKeysWithValues: fetched.map { ($0.id, $0) })
            
            for (idx, id) in ids.enumerated() where results[idx] == nil {
                if let song = fetchedMap[id] {
                    results[idx] = song
                    let key = "song:\(id.uuidString)"
                    cache.save(object: song, for: key)
                }
            }
            print("[UnifiedSongService] fetchSongs db fetch: \(fetched.count)/\(missingIds.count)")
        }
        
        return results.compactMap { $0 }
    }
    
    func searchSongs(query: String, limit: Int = 25) async throws -> [Song] {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let key = "search:\(normalizedQuery):\(limit)"
        
        if let cached: [Song] = cache.load(type: [Song].self, for: key, ttl: 10 * 60) {
            print("[UnifiedSongService] searchSongs cache hit: \(query)")
            return cached
        }
        
        // Parallel search across platforms, tolerate failures
        async let spotifyResults: [Song] = (try? await SpotifyService.shared.searchSongs(query: query, limit: limit)) ?? []
        async let appleResults: [Song] = (try? await AppleMusicService.shared.searchSongs(query: query, limit: limit)) ?? []
        
        var combined = await spotifyResults + appleResults
        combined = deduplicateSongs(combined)
        if combined.count > limit {
            combined = Array(combined.prefix(limit))
        }
        
        cache.save(object: combined, for: key)
        print("[UnifiedSongService] searchSongs fetched: \(combined.count) results")
        return combined
    }
    
    func getRecentlyPlayed(limit: Int = 50) async throws -> [Song] {
        let key = "recent:\(limit)"
        
        if let cached: [Song] = cache.load(type: [Song].self, for: key, ttl: 10 * 60) {
            print("[UnifiedSongService] recentlyPlayed cache hit (count=\(cached.count))")
            return cached
        }
        
        // Try DB first using richer path (blocked-song filtering + artwork normalization)
        do {
            if let userId = await AuthService.shared.session?.user.id {
                let history: [ListeningHistory] = try await SupabaseService.shared.fetchListeningHistory(userId: userId, limit: limit)
                let dbSongs: [Song] = history.compactMap { $0.song }
                if !dbSongs.isEmpty {
                    cache.save(object: dbSongs, for: key)
                    print("[UnifiedSongService] recentlyPlayed from DB (history join): count=\(dbSongs.count)")
                    return dbSongs
                } else {
                    print("[UnifiedSongService] DB returned 0 recent songs; falling back to platforms")
                }
            } else {
                print("[UnifiedSongService] No session user; skipping DB recent and using platforms")
            }
        } catch {
            print("[UnifiedSongService] DB recent failed (\(error.localizedDescription)); trying platforms")
        }
        
        // Parallel platform fetch
        async let spotifyResults: [Song] = (try? await SpotifyService.shared.getRecentlyPlayed(limit: limit)) ?? []
        async let appleResults: [Song] = (try? await AppleMusicService.shared.getRecentlyPlayed(limit: limit)) ?? []
        
        var all = await spotifyResults + appleResults
        print("[UnifiedSongService] platform fetch totals: spotify=\(await spotifyResults.count) apple=\(await appleResults.count)")
        all.sort { (a, b) in
            (a.playedAt ?? .distantPast) > (b.playedAt ?? .distantPast)
        }
        let beforeDedup = all.count
        all = deduplicateSongs(all)
        let afterDedup = all.count
        if all.count > limit {
            all = Array(all.prefix(limit))
        }
        
        cache.save(object: all, for: key)
        print("[UnifiedSongService] recentlyPlayed from platforms: beforeDedup=\(beforeDedup) afterDedup=\(afterDedup) final=\(all.count)")
        return all
    }
    
    func getAlbumTracks(album: Album) async throws -> [Song] {
        let key = "albumTracks:\(album.id.uuidString)"
        
        if let cached: [Song] = cache.load(type: [Song].self, for: key, ttl: 30 * 60) {
            print("[UnifiedSongService] albumTracks cache hit: \(album.title)")
            return cached
        }
        
        var tracks: [Song] = []
        
        // Try platform with album's native ID first
        if let appleId = album.appleMusicId, !appleId.isEmpty {
            tracks = (try? await AppleMusicService.shared.getAlbumTracks(albumId: appleId)) ?? []
        } else if let spotifyId = album.spotifyId, !spotifyId.isEmpty {
            tracks = (try? await SpotifyService.shared.getAlbumTracks(albumId: spotifyId)) ?? []
        }
        
        // Fallback to name-based search on Apple Music
        if tracks.isEmpty {
            tracks = (try? await AppleMusicService.shared.getAlbumTracks(albumName: album.title, artistName: album.artist)) ?? []
        }
        
        tracks = deduplicateSongs(tracks)
        cache.save(object: tracks, for: key)
        print("[UnifiedSongService] albumTracks fetched: \(tracks.count) for \(album.title)")
        return tracks
    }
    
    func getPlaylistTracks(playlist: Playlist) async throws -> [Song] {
        let key = "playlistTracks:\(playlist.id)"
        
        if let cached: [Song] = cache.load(type: [Song].self, for: key, ttl: 30 * 60) {
            print("[UnifiedSongService] playlistTracks cache hit: \(playlist.name)")
            return cached
        }
        
        let tracks: [Song]
        switch playlist.platform {
        case "spotify":
            tracks = try await SpotifyService.shared.getPlaylistTracks(playlistId: playlist.platformId)
        case "apple_music":
            tracks = try await AppleMusicService.shared.getPlaylistTracks(playlistId: playlist.platformId)
        default:
            throw NSError(domain: "UnifiedSongService", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unsupported platform: \(playlist.platform)"])
        }
        
        let deduped = deduplicateSongs(tracks)
        cache.save(object: deduped, for: key)
        print("[UnifiedSongService] playlistTracks fetched: \(deduped.count) for \(playlist.name)")
        return deduped
    }
    
    // MARK: - Cache invalidation
    
    func invalidateRecentlyPlayed() {
        cache.remove(for: "recent:50")
        cache.remove(for: "recent:30")
        cache.remove(for: "recent:20")
        print("[UnifiedSongService] invalidated recently played cache")
    }
    
    func invalidateSearch(query: String) {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        cache.remove(for: "search:\(normalized):25")
        cache.remove(for: "search:\(normalized):50")
        print("[UnifiedSongService] invalidated search cache for: \(query)")
    }
    
    // MARK: - Helpers
    
    private func deduplicateSongs(_ songs: [Song]) -> [Song] {
        var seen = Set<String>()
        var result: [Song] = []
        
        for song in songs {
            // Create dedup key from multiple identifiers
            let identifiers = [
                song.isrc,
                song.spotifyId,
                song.appleMusicId,
                "\(song.title.lowercased())|\(song.artist.lowercased())"
            ].compactMap { $0?.isEmpty == false ? $0 : nil }
            
            let key = identifiers.joined(separator: "|")
            if !seen.contains(key) {
                seen.insert(key)
                result.append(song)
            }
        }
        
        return result
    }
}
