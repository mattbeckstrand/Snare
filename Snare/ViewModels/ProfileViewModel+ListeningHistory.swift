import Foundation

// MARK: - Listening History

extension ProfileViewModel {

    func fetchListeningHistoryOptimized() async {
        guard let userId = user?.id else {
            await MainActor.run {
                self.listeningHistory = []
                self.listeningHistoryDisplay = []
                self.totalListeningHistoryCount = 0
            }
            return
        }

        // Check if listening history is enabled
        let enableHistory: Bool = {
            if UserDefaults.standard.object(forKey: "enableListeningHistory") == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: "enableListeningHistory")
        }()

        // If listening history is disabled, clear the display but keep the data in case it's re-enabled
        if !enableHistory {
            await MainActor.run {
                self.listeningHistoryDisplay = []
                self.totalListeningHistoryCount = 0
            }
            return
        }

        // Begin loading state for top artists
        let needsTopArtistRefresh = (lastTopArtistsFetch == nil) ||
            (lastTopArtistsFetch.map { Date().timeIntervalSince($0) >= topArtistsTTL } ?? true) ||
            artistDisplayItems.isEmpty

        if needsTopArtistRefresh {
            await MainActor.run {
                self.isLoadingTopArtists = true
            }
        }

        // Begin loading state for top albums
        let needsTopAlbumRefresh = (lastTopAlbumsFetch == nil) ||
            (lastTopAlbumsFetch.map { Date().timeIntervalSince($0) >= topAlbumsTTL } ?? true) ||
            albumDisplayItems.isEmpty

        if needsTopAlbumRefresh {
            await MainActor.run {
                self.isLoadingTopAlbums = true
            }
        }

        do {
            // Fetch count and history in parallel
            let (count, history) = await withTaskGroup(of: (String, Any).self) { group in
                group.addTask {
                    do {
                        let count = try await self.supabaseService.getListeningHistoryCount(userId: Foundation.UUID(uuidString: userId) ?? Foundation.UUID())
                        return ("count", count)
                    } catch {
                        return ("count", 0)
                    }
                }

                group.addTask {
                    do {
                        let history = try await self.supabaseService.fetchListeningHistory(userId: Foundation.UUID(uuidString: userId) ?? Foundation.UUID(), limit: 500)
                        return ("history", history)
                    } catch {
                        return ("history", [])
                    }
                }

                var results: [String: Any] = [:]
                for await (key, value) in group {
                    results[key] = value
                }

                let count = results["count"] as? Int ?? 0
                let history = results["history"] as? [ListeningHistory] ?? []

                return (count, history)
            }

            await MainActor.run {
                self.totalListeningHistoryCount = count
                self.listeningHistory = history
                self.listeningHistoryDisplay = self.createDisplayItemsWithPlayCounts(history)
                self.updateDisplayItems()
            }
            // Persist count to cache for instant hydration on next load
            if let uid = self.user?.id ?? AuthService.shared.session?.user.id.uuidString {
                CacheService.shared.save(object: count, for: "user_listen_count_\(uid)")
                print("[ProfileVM] Saved listenCount=\(count) to cache for user=\(uid)")
            }

            // Load top artists and albums in parallel if needed
            await withTaskGroup(of: Void.self) { group in
                if needsTopArtistRefresh {
                    group.addTask {
                        await self.loadTopArtistsFromDBOptimized()
                    }
                }

                if needsTopAlbumRefresh {
                    group.addTask {
                        await self.loadTopAlbumsFromDBOptimized()
                    }
                }
            }
        } catch {
            await MainActor.run {
                self._error = error
                self.isLoadingTopArtists = false
                self.isLoadingTopAlbums = false
            }
        }
    }

    func loadTopArtistsFromDBOptimized() async {
        guard let userId = user?.id else { return }

        // Check cache freshness
        if let lastFetch = lastTopArtistsFetch, Date().timeIntervalSince(lastFetch) < topArtistsTTL {
            await MainActor.run {
                self.artistDisplayItems = self.cacheService.load(type: [ArtistDisplayItem].self, for: self.topArtistsCacheKey) ?? []
                self.isLoadingTopArtists = false
            }
            return
        }

        do {
            // Use ListeningStatsService for better performance
            let topArtists = try await ListeningStatsService.shared.getTopArtists(userId: userId, limit: 50)

            await MainActor.run {
                self.artistDisplayItems = topArtists.map { artistWithPlays in
                    ArtistDisplayItem(
                        id: UUID(),
                        artistName: artistWithPlays.artistDisplay,
                        playCount: artistWithPlays.playCount,
                        lastPlayed: Date(), // Placeholder, as this data is not available
                        topSong: "", // Placeholder, as this data is not available
                        sources: [] // Placeholder, as this data is not available
                    )
                }

                // Cache the results
                self.cacheService.save(object: self.artistDisplayItems, for: self.topArtistsCacheKey)
                self.lastTopArtistsFetch = Date()
                self.isLoadingTopArtists = false
            }
        } catch {
            await MainActor.run {
                self.isLoadingTopArtists = false
            }
        }
    }

    /// Optimized top albums loading
    func loadTopAlbumsFromDBOptimized() async {
        guard let userId = user?.id else { return }

        // Check cache freshness
        if let lastFetch = lastTopAlbumsFetch, Date().timeIntervalSince(lastFetch) < topAlbumsTTL {
            await MainActor.run {
                self.albumDisplayItems = self.cacheService.load(type: [AlbumDisplayItem].self, for: self.topAlbumsCacheKey) ?? []
                self.isLoadingTopAlbums = false
            }
            return
        }

        do {
            // Use ListeningStatsService for better performance
            let topAlbums = try await ListeningStatsService.shared.getTopAlbums(userId: userId, limit: 50)

            await MainActor.run {
                self.albumDisplayItems = topAlbums.map { albumWithPlays in
                    AlbumDisplayItem(
                        id: UUID(),
                        albumName: albumWithPlays.albumDisplay,
                        artistName: albumWithPlays.artistDisplay,
                        playCount: albumWithPlays.playCount,
                        lastPlayed: Date(), // Placeholder, as this data is not available
                        albumArtUrl: albumWithPlays.artworkUrl,
                        sources: Set(["aggregated"])
                    )
                }

                // Cache the results
                self.cacheService.save(object: self.albumDisplayItems, for: self.topAlbumsCacheKey)
                self.lastTopAlbumsFetch = Date()
                self.isLoadingTopAlbums = false
            }
        } catch {
            await MainActor.run {
                self.isLoadingTopAlbums = false
            }
        }
    }

    // MARK: - Load Top Albums Using Database RPC with caching

    func loadTopAlbumsFromDB() async {
        guard let userId = user?.id else { return }

        // Check cache freshness
        if let lastFetch = lastTopAlbumsFetch, Date().timeIntervalSince(lastFetch) < topAlbumsTTL {
            await MainActor.run {
                self.albumDisplayItems = cacheService.load(type: [AlbumDisplayItem].self, for: topAlbumsCacheKey) ?? []
                self.isLoadingTopAlbums = false
            }
            return
        }

        // Load from cache first
        if let cachedAlbums: [AlbumDisplayItem] = cacheService.load(type: [AlbumDisplayItem].self, for: topAlbumsCacheKey) {
            await MainActor.run {
                self.albumDisplayItems = cachedAlbums
                self.isLoadingTopAlbums = false
            }
        }

        do {
            let rows = try await ListeningStatsService.shared.getTopAlbums(userId: userId, limit: 50)

            let items: [AlbumDisplayItem] = rows.map { row in
                AlbumDisplayItem(
                    id: UUID(),
                    albumName: row.albumDisplay,
                    artistName: row.artistDisplay,
                    playCount: row.playCount,
                    lastPlayed: Date(),
                    albumArtUrl: row.artworkUrl,
                    sources: Set(["aggregated"])
                )
            }

            // Compare with existing data to avoid unnecessary UI updates
            if self.albumDisplayItems != items {
                await MainActor.run {
                    self.albumDisplayItems = items
                    self.isLoadingTopAlbums = false
                    // Save to cache
                    self.cacheService.save(object: items, for: self.topAlbumsCacheKey)
                }
            }
            // Update fetch timestamp regardless
            self.lastTopAlbumsFetch = Date()
        } catch {
            await MainActor.run {
                self._error = error
                self.isLoadingTopAlbums = false
            }
        }
    }

    func createDisplayItemsWithPlayCounts(_ history: [ListeningHistory]) -> [ListeningHistoryDisplayItem] {
        // Group listening history by song ID and count plays
        var songData: [UUID: (song: Song, playCount: Int, lastPlayed: Date, source: String)] = [:]

        // Process each listening history entry
        for entry in history {
            guard let song = entry.song else { continue }
            let songId = song.id

            if let existing = songData[songId] {
                // Update play count and last played date if this entry is more recent
                let newPlayCount = existing.playCount + 1
                let newLastPlayed = entry.timestamp > existing.lastPlayed ? entry.timestamp : existing.lastPlayed
                songData[songId] = (song: song, playCount: newPlayCount, lastPlayed: newLastPlayed, source: entry.source)
            } else {
                // First time seeing this song
                songData[songId] = (song: song, playCount: 1, lastPlayed: entry.timestamp, source: entry.source)
            }
        }

        // Convert to display items and sort by play count (most played first), then by last played
        return songData.values
            .map { data in
                ListeningHistoryDisplayItem(
                    id: data.song.id,
                    song: data.song,
                    playCount: data.playCount,
                    lastPlayed: data.lastPlayed,
                    source: data.source
                )
            }
            .sorted { first, second in
                // Sort by play count first (descending), then by last played (descending)
                if first.playCount != second.playCount {
                    return first.playCount > second.playCount
                }
                return first.lastPlayed > second.lastPlayed
            }
    }

    func updateDisplayItems() {
        let filteredHistory = filterHistoryByTimePeriod(listeningHistory, period: selectedTimePeriod)

        songDisplayItems = createSongDisplayItems(from: filteredHistory)
    }

    func updateSelectedFilters(timePeriod: ListeningHistoryTimePeriod?, contentType: ListeningHistoryContentType?) {
        if let timePeriod = timePeriod {
            self.selectedTimePeriod = timePeriod
        }
        if let contentType = contentType {
            self.selectedContentType = contentType
        }
        self.updateDisplayItems()
    }

    func filterHistoryByTimePeriod(_ history: [ListeningHistory], period: ListeningHistoryTimePeriod) -> [ListeningHistory] {
        let now = Date()
        let calendar = Calendar.current

        let startDate: Date
        switch period {
        case .allTime:
            return history // No filtering needed
        case .sevenDays:
            startDate = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        case .thirtyDays:
            startDate = calendar.date(byAdding: .day, value: -30, to: now) ?? now
        case .ninetyDays:
            startDate = calendar.date(byAdding: .day, value: -90, to: now) ?? now
        case .lastYear:
            startDate = calendar.date(byAdding: .year, value: -1, to: now) ?? now
        }

        return history.filter { $0.timestamp >= startDate }
    }

    func createSongDisplayItems(from history: [ListeningHistory]) -> [SongDisplayItem] {
        var songData: [UUID: (song: Song, playCount: Int, lastPlayed: Date, sources: Set<String>)] = [:]

        // Process each listening history entry
        for entry in history {
            guard let song = entry.song else { continue }
            let songId = song.id

            if let existing = songData[songId] {
                // Update play count, last played date if more recent, and add source
                let newPlayCount = existing.playCount + 1
                let newLastPlayed = entry.timestamp > existing.lastPlayed ? entry.timestamp : existing.lastPlayed
                var sources = existing.sources
                sources.insert(entry.source)
                songData[songId] = (song: song, playCount: newPlayCount, lastPlayed: newLastPlayed, sources: sources)
            } else {
                // First time seeing this song
                songData[songId] = (song: song, playCount: 1, lastPlayed: entry.timestamp, sources: Set([entry.source]))
            }
        }

        // Convert to display items and sort by play count (most played first), then by last played
        return songData.values
            .map { data in
                SongDisplayItem(
                    id: data.song.id,
                    song: data.song,
                    playCount: data.playCount,
                    lastPlayed: data.lastPlayed,
                    sources: data.sources
                )
            }
            .sorted { first, second in
                if first.playCount != second.playCount {
                    return first.playCount > second.playCount
                }
                return first.lastPlayed > second.lastPlayed
            }
    }

    func createAlbumDisplayItems(from history: [ListeningHistory]) -> [AlbumDisplayItem] {
        let validHistory = history.compactMap { entry -> (Song, ListeningHistory)? in
            guard let song = entry.song else { return nil }
            return (song, entry)
        }

        let groupedByAlbum = Dictionary(grouping: validHistory, by: { "\($0.0.album)-\($0.0.artist)" })

        return groupedByAlbum.compactMap { (albumKey, songHistories) -> AlbumDisplayItem? in
            guard let firstHistory = songHistories.first else { return nil }
            let song = firstHistory.0

            return AlbumDisplayItem(
                id: UUID(),
                albumName: song.album,
                artistName: song.artist,
                playCount: songHistories.count,
                lastPlayed: songHistories.max(by: { $0.1.timestamp < $1.1.timestamp })?.1.timestamp ?? Date(),
                albumArtUrl: song.albumArtUrl,
                sources: Set(songHistories.map { $0.1.source })
            )
        }.sorted(by: { $0.playCount > $1.playCount })
    }

    func createArtistDisplayItems(from history: [ListeningHistory]) -> [ArtistDisplayItem] {
        // Group plays by the full artist string (no splitting on features/collaborations)
        var artistData: [String: (id: UUID, artistName: String, playCount: Int, lastPlayed: Date, songCounts: [String: Int], sources: Set<String>)] = [:]

        for entry in history {
            guard let song = entry.song else { continue }
            let artistKey = song.artist.lowercased()
            let artistName = song.artist

            if let existing = artistData[artistKey] {
                let newPlayCount = existing.playCount + 1
                let newLastPlayed = entry.timestamp > existing.lastPlayed ? entry.timestamp : existing.lastPlayed
                var songCounts = existing.songCounts
                songCounts[song.title] = (songCounts[song.title] ?? 0) + 1
                var sources = existing.sources
                sources.insert(entry.source)
                artistData[artistKey] = (id: existing.id, artistName: artistName, playCount: newPlayCount, lastPlayed: newLastPlayed, songCounts: songCounts, sources: sources)
            } else {
                // First occurrence of this artist
                artistData[artistKey] = (
                    id: UUID(),
                    artistName: artistName,
                    playCount: 1,
                    lastPlayed: entry.timestamp,
                    songCounts: [song.title: 1],
                    sources: Set([entry.source])
                )
            }
        }

        // Convert aggregated data into display items
        return artistData.values
            .map { data in
                let topSong = data.songCounts.max { $0.value < $1.value }?.key ?? "Unknown"
                return ArtistDisplayItem(
                    id: data.id,
                    artistName: data.artistName,
                    playCount: data.playCount,
                    lastPlayed: data.lastPlayed,
                    topSong: topSong,
                    sources: data.sources
                )
            }
            .sorted { first, second in
                if first.playCount != second.playCount {
                    return first.playCount > second.playCount
                }
                return first.lastPlayed > second.lastPlayed
            }
    }

    // MARK: - Force Refresh

    func forceRefreshListeningHistory() async {
        guard let userId = user?.id else { return }
        SupabaseService.shared.clearListeningHistoryCache(for: UUID(uuidString: userId)!)
        await fetchListeningHistoryOptimized()
    }

    func forceRefreshTopAlbums() async {
        // Clear cache and reset timestamp
        cacheService.remove(for: topAlbumsCacheKey)
        lastTopAlbumsFetch = nil

        // Reload top albums
        await loadTopAlbumsFromDBOptimized()
    }

    /// Force refresh top artists data
    func forceRefreshTopArtists() async {
        // Clear cache and reset timestamp
        cacheService.remove(for: topArtistsCacheKey)
        lastTopArtistsFetch = nil

        // Reload top artists
        await loadTopArtistsFromDBOptimized()
    }
}
