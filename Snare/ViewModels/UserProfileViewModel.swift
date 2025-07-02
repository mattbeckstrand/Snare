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
    
    // Listening history (for friend's stats)
    @Published var listeningHistory: [ListeningHistory] = []
    @Published var songDisplayItems: [SongDisplayItem] = []
    @Published var albumDisplayItems: [AlbumDisplayItem] = []
    @Published var artistDisplayItems: [ArtistDisplayItem] = []
    @Published var selectedTimePeriod: TimePeriod = .allTime
    @Published var selectedContentType: ContentType = .songs

    private let profileService = ProfileService.shared
    private let relationshipService = RelationshipService.shared
    private let musicService = MusicService.shared
    private let supabaseService = SupabaseService.shared

    func loadData(for userID: UUID, currentUserID: String) async {
        self.isLoading = true
        self.error = nil

        do {
            // Convert currentUserID string to UUID for relationship status check
            guard let currentUserUUID = UUID(uuidString: currentUserID) else {
                throw NSError(domain: "UserProfileViewModel", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid current user ID"])
            }

            // Phase 1 – minimal data needed to calculate privacy / relationship
            async let userProfileTask = profileService.fetchUserProfile(userId: userID.uuidString)
            async let relationshipStatusTask = relationshipService.getRelationshipStatus(for: userID, currentUserId: currentUserUUID)

            let profile = try await userProfileTask
            let status = try await relationshipStatusTask

            // Update published properties from phase 1
            self.user = profile
            self.relationshipStatus = status

            // Determine if viewer can see full content
            let isPrivate = profile.privacy_settings?.is_private_account ?? false
            let canViewProfile = !isPrivate || status == .following || status == .isSelf

            // Phase 2 – data that is always safe to expose (followers / following counts)
            async let followersListTask = relationshipService.fetchFollowers(for: userID)
            async let followingListTask = relationshipService.fetchFollowing(for: userID)

            self.followers = try await followersListTask
            self.following = try await followingListTask

            // Phase 3 – heavy / private data fetched only if viewer is allowed
            if canViewProfile {
                async let favoritesTask = musicService.fetchUserFavorites(for: userID.uuidString)
                let userFavorites = try await favoritesTask

                // Only show favorites if allowed by privacy settings
                if profile.privacy_settings?.show_favorites ?? true {
                    self.favoriteSongs = userFavorites.filter { $0.itemType == "song" }
                    self.favoriteAlbums = userFavorites.filter { $0.itemType == "album" }
                    self.favoriteArtists = userFavorites.filter { $0.itemType == "artist" }
                }

                // Respect privacy settings for listening history
                if let privacy = profile.privacy_settings,
                   (privacy.share_listening_stats ?? true) && (privacy.show_listening_activity ?? true) {
                    await fetchListeningHistory(for: userID)
                }
            } else {
                // Ensure sensitive collections are empty
                self.favoriteSongs = []
                self.favoriteAlbums = []
                self.favoriteArtists = []
                self.listeningHistory = []
                self.songDisplayItems = []
                self.albumDisplayItems = []
                self.artistDisplayItems = []
            }
        } catch let fetchError {
            self.error = "Failed to load profile: \(fetchError.localizedDescription)"
        }

        self.isLoading = false
    }

    func followUser(targetUserID: UUID) async {
        guard let user = self.user, let privacySettings = user.privacy_settings else {
            self.error = "User profile not loaded."
            return
        }

        // Default to public if privacy settings are missing
        let isPrivate = privacySettings.is_private_account ?? false
        
        do {
            try await relationshipService.follow(userId: targetUserID, isPrivate: isPrivate)
            
            if isPrivate {
                self.relationshipStatus = .pending
            } else {
                self.relationshipStatus = .following
            }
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
    
    // MARK: - Listening History Methods
    
    func fetchListeningHistory(for userID: UUID) async {
        do {
            listeningHistory = try await supabaseService.fetchListeningHistory(userId: userID, limit: 500)
            
            // Create enhanced display items
            updateDisplayItems()
        } catch {
            self.error = "Failed to load listening history: \(error.localizedDescription)"
        }
    }
    
    func updateDisplayItems() {
        let filteredHistory = filterHistoryByTimePeriod(listeningHistory, period: selectedTimePeriod)
        
        songDisplayItems = createSongDisplayItems(from: filteredHistory)
        albumDisplayItems = createAlbumDisplayItems(from: filteredHistory)
        artistDisplayItems = createArtistDisplayItems(from: filteredHistory)
    }
    
    private func filterHistoryByTimePeriod(_ history: [ListeningHistory], period: TimePeriod) -> [ListeningHistory] {
        let now = Date()
        let calendar = Calendar.current
        
        let startDate: Date
        switch period {
        case .allTime:
            return history // No filtering needed
        case .thisYear:
            startDate = calendar.dateInterval(of: .year, for: now)?.start ?? now
        case .thisMonth:
            startDate = calendar.dateInterval(of: .month, for: now)?.start ?? now
        }
        
        return history.filter { $0.timestamp >= startDate }
    }
    
    private func createSongDisplayItems(from history: [ListeningHistory]) -> [SongDisplayItem] {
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
    
    private func createAlbumDisplayItems(from history: [ListeningHistory]) -> [AlbumDisplayItem] {
        var albumData: [String: (albumName: String, artistName: String, playCount: Int, lastPlayed: Date, albumArtUrl: String, sources: Set<String>)] = [:]
        
        // Process each listening history entry
        for entry in history {
            guard let song = entry.song else { continue }
            
            // Use album name + artist as key to avoid duplicates across artists
            let albumKey = "\(song.album)-\(song.artist)".lowercased()
            
            if let existing = albumData[albumKey] {
                // Update play count, last played date if more recent, and add source
                let newPlayCount = existing.playCount + 1
                let newLastPlayed = entry.timestamp > existing.lastPlayed ? entry.timestamp : existing.lastPlayed
                var sources = existing.sources
                sources.insert(entry.source)
                albumData[albumKey] = (albumName: existing.albumName, artistName: existing.artistName, playCount: newPlayCount, lastPlayed: newLastPlayed, albumArtUrl: existing.albumArtUrl, sources: sources)
            } else {
                // First time seeing this album
                albumData[albumKey] = (albumName: song.album, artistName: song.artist, playCount: 1, lastPlayed: entry.timestamp, albumArtUrl: song.albumArtUrl, sources: Set([entry.source]))
            }
        }
        
        // Convert to display items and sort by play count (most played first), then by last played
        return albumData.values
            .map { data in
                AlbumDisplayItem(
                    id: Foundation.UUID(),
                    albumName: data.albumName,
                    artistName: data.artistName,
                    playCount: data.playCount,
                    lastPlayed: data.lastPlayed,
                    albumArtUrl: data.albumArtUrl,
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
    
    private func createArtistDisplayItems(from history: [ListeningHistory]) -> [ArtistDisplayItem] {
        var artistData: [String: (artistName: String, playCount: Int, lastPlayed: Date, songCounts: [String: Int], sources: Set<String>)] = [:]
        
        // Process each listening history entry
        for entry in history {
            guard let song = entry.song else { continue }
            let artistKey = song.artist.lowercased()
            
            if let existing = artistData[artistKey] {
                // Update play count, last played date if more recent, song counts, and add source
                let newPlayCount = existing.playCount + 1
                let newLastPlayed = entry.timestamp > existing.lastPlayed ? entry.timestamp : existing.lastPlayed
                var songCounts = existing.songCounts
                songCounts[song.title] = (songCounts[song.title] ?? 0) + 1
                var sources = existing.sources
                sources.insert(entry.source)
                artistData[artistKey] = (artistName: existing.artistName, playCount: newPlayCount, lastPlayed: newLastPlayed, songCounts: songCounts, sources: sources)
            } else {
                // First time seeing this artist
                var songCounts: [String: Int] = [:]
                songCounts[song.title] = 1
                artistData[artistKey] = (artistName: song.artist, playCount: 1, lastPlayed: entry.timestamp, songCounts: songCounts, sources: Set([entry.source]))
            }
        }
        
        // Convert to display items and sort by play count (most played first), then by last played
        return artistData.values
            .map { data in
                // Find the most played song for this artist
                let topSong = data.songCounts.max(by: { $0.value < $1.value })?.key ?? "Unknown"
                
                return ArtistDisplayItem(
                    id: Foundation.UUID(),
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
    
    func updateSelectedFilters(timePeriod: TimePeriod? = nil, contentType: ContentType? = nil) {
        var shouldUpdate = false
        
        if let timePeriod = timePeriod, timePeriod != selectedTimePeriod {
            selectedTimePeriod = timePeriod
            shouldUpdate = true
        }
        
        if let contentType = contentType, contentType != selectedContentType {
            selectedContentType = contentType
            shouldUpdate = true
        }
        
        if shouldUpdate {
            updateDisplayItems()
        }
    }
} 