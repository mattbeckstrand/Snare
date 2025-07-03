import Foundation
import SwiftUI
import Combine

@MainActor
class ProfileViewModel: ObservableObject {
    static let shared = ProfileViewModel()
    
    @Published var user: Profile?
    @Published var userActivities: [ListeningHistory]?
    @Published var platformConnections: [PlatformConnection] = []
    @Published var favoriteSongs: [Song] = []
    @Published var favoriteAlbums: [Album] = []
    @Published var favoriteArtists: [String] = []
    @Published var listeningHistory: [ListeningHistory] = []
    @Published var listeningHistoryDisplay: [ListeningHistoryDisplayItem] = []
    @Published var showingActivitySheet = false
    @Published var isLoading = false
    @Published var error: Error?
    @Published var songSearchText: String = ""
    
    // Enhanced listening history display
    @Published var songDisplayItems: [SongDisplayItem] = []
    @Published var albumDisplayItems: [AlbumDisplayItem] = []
    @Published var artistDisplayItems: [ArtistDisplayItem] = []
    @Published var selectedTimePeriod: TimePeriod = .allTime
    @Published var selectedContentType: ContentType = .songs
    
    // Computed property to get error message string
    var errorMessage: String? {
        return error?.localizedDescription
    }
    @Published var albumSearchText: String = ""
    @Published var artistSearchText: String = ""
    @Published var debouncedSongResults: [Song] = []
    @Published var debouncedAlbumResults: [Album] = []
    @Published var debouncedArtistResults: [String] = []
    @Published var isSearchingSongs = false
    @Published var isSearchingAlbums = false
    @Published var isSearchingArtists = false
    @Published var searchError: String?
    
    @Published var followers: [Profile] = []
    @Published var following: [Profile] = []
    @Published var followerCount: Int = 0
    @Published var followingCount: Int = 0
    
    private let supabaseService: SupabaseService
    private let profileService: ProfileService
    private let musicService: MusicService
    private var cancellables = Set<AnyCancellable>()
    private var songSearchTask: Task<Void, Never>?
    private var albumSearchTask: Task<Void, Never>?
    private var artistSearchTask: Task<Void, Never>?
    
    // Track if data has been loaded to avoid unnecessary re-fetching
    private var hasLoadedProfile = false
    private var hasLoadedFavorites = false
    private var hasLoadedFollowerInfo = false
    
    private init() {
        self.supabaseService = SupabaseService.shared
        self.profileService = ProfileService.shared
        self.musicService = MusicService.shared
        print("🎯 ProfileViewModel.shared initialized")
        $songSearchText
            .debounce(for: .milliseconds(350), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] text in
                self?.performSongSearch(query: text)
            }.store(in: &cancellables)
        $albumSearchText
            .debounce(for: .milliseconds(350), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] text in
                self?.performAlbumSearch(query: text)
            }.store(in: &cancellables)
        $artistSearchText
            .debounce(for: .milliseconds(350), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] text in
                self?.performArtistSearch(query: text)
            }.store(in: &cancellables)
    }
    
    func fetchUserProfile() async throws {
        do {
            let profile = try await profileService.fetchCurrentUserProfileAsync()
            await MainActor.run {
                self.user = profile
                
                // Preload the avatar image if available
                if let avatarUrl = profile.avatarURL, !avatarUrl.isEmpty {
                    print("🚀 Preloading avatar for user: \(profile.displayName ?? "Unknown")")
                    ImageCacheService.shared.preloadImage(urlString: avatarUrl)
                }
            }
        } catch {
            // Re-throw the error to be handled by the caller
            throw error
        }
    }
    
    func fetchPlatformConnections() async {
        do {
            platformConnections = try await supabaseService.getPlatformConnections()
        } catch {
            self.error = error
        }
    }
    
    func showMusicActivity() {
        showingActivitySheet = true
    }
    
    func updateProfile(name: String, bio: String, image: UIImage?) async {
        isLoading = true
        defer { isLoading = false }
        do {
            var avatarUrl: String? = nil
            if let image = image {
                avatarUrl = try await profileService.uploadProfileImage(image)
            }
            guard let currentUser = try? await profileService.fetchCurrentUserProfileAsync() else {
                throw NSError(domain: "Profile", code: 404, userInfo: [NSLocalizedDescriptionKey: "User not found"])
            }
            let updatedProfile = Profile(
                id: currentUser.id,
                username: currentUser.username,
                display_name: name,
                avatar_url: avatarUrl ?? currentUser.avatar_url,
                bio: bio,
                created_at: currentUser.created_at,
                theme_preference: currentUser.theme_preference,
                notification_settings: currentUser.notification_settings,
                privacy_settings: currentUser.privacy_settings,
                website_links: currentUser.website_links,
                name: currentUser.name,
                provider: currentUser.provider,
                password: currentUser.password
            )
            try await profileService.updateProfile(updatedProfile)
            try await fetchUserProfile()
        } catch {
            self.error = error
        }
    }
    
    func fetchData() async {
        print("🔄 ProfileViewModel.fetchData() called - hasLoadedProfile: \(hasLoadedProfile)")
        
        // Only fetch if we haven't loaded profile data yet
        guard !hasLoadedProfile else {
            print("✅ Profile data already loaded, skipping fetch")
            return
        }
        
        isLoading = true
        
        do {
            // Load user profile first to get avatar URL immediately
            try await fetchUserProfile()
            hasLoadedProfile = true
            
            // Then load favorites in the background
            await fetchFavorites()
        } catch {
            self.error = error
        }
        
        isLoading = false
    }
    
    func fetchFavorites() async {
        print("🔄 ProfileViewModel.fetchFavorites() called - hasLoadedFavorites: \(hasLoadedFavorites)")
        
        // Only fetch if we haven't loaded favorites yet
        guard !hasLoadedFavorites else {
            print("✅ Favorites already loaded, skipping fetch")
            return
        }
        
        do {
            async let songsTask = musicService.getFavoriteSongs()
            async let albumsTask = musicService.getFavoriteAlbums()
            
            // Get current user ID for artists
            guard let session = AuthService.shared.session else {
                throw NSError(domain: "ProfileViewModel", code: 401, userInfo: [NSLocalizedDescriptionKey: "No active session"])
            }
            let userId = session.user.id
            async let artistsTask = musicService.getFavoriteArtists(for: userId)
            
            let (songs, albums, artists) = try await (songsTask, albumsTask, artistsTask)
            
            await MainActor.run {
                self.favoriteSongs = songs
                self.favoriteAlbums = albums
                self.favoriteArtists = artists
                self.hasLoadedFavorites = true
                print("✅ Loaded \(songs.count) songs, \(albums.count) albums, \(artists.count) artists")
            }
        } catch {
            await MainActor.run {
                self.error = error
            }
        }
    }
    
    func fetchListeningHistory() async {
        guard let userId = user?.id else {
            listeningHistory = []
            listeningHistoryDisplay = []
            return
        }
        
        do {
            print("[DEBUG] ProfileViewModel: Fetching listening history for user: \(userId)")
            // Use much higher limit and proper service
            listeningHistory = try await supabaseService.fetchListeningHistory(userId: Foundation.UUID(uuidString: userId) ?? Foundation.UUID(), limit: 500)
            print("[DEBUG] ProfileViewModel: Fetched \(listeningHistory.count) listening history entries")
            
            // Create display items with play counts
            listeningHistoryDisplay = createDisplayItemsWithPlayCounts(listeningHistory)
            print("[DEBUG] ProfileViewModel: Created \(listeningHistoryDisplay.count) unique songs with play counts")
            
            // Create enhanced display items
            updateDisplayItems()
        } catch {
            print("Error fetching listening history: \(error.localizedDescription)")
            self.error = error
            // Don't clear the array on error - keep showing existing data if any
        }
    }
    
    private func createDisplayItemsWithPlayCounts(_ history: [ListeningHistory]) -> [ListeningHistoryDisplayItem] {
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
        albumDisplayItems = createAlbumDisplayItems(from: filteredHistory)
        artistDisplayItems = createArtistDisplayItems(from: filteredHistory)
        
        print("[DEBUG] ProfileViewModel: Updated display items - Songs: \(songDisplayItems.count), Albums: \(albumDisplayItems.count), Artists: \(artistDisplayItems.count)")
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
    
    func fetchFollowerInfo() async {
        print("🔄 ProfileViewModel.fetchFollowerInfo() called - hasLoadedFollowerInfo: \(hasLoadedFollowerInfo)")
        
        // Only fetch if we haven't loaded follower info yet
        guard !hasLoadedFollowerInfo else {
            print("✅ Follower info already loaded, skipping fetch")
            return
        }
        
        do {
            let relationshipService = RelationshipService.shared
            
            // Get current user ID
            guard let session = AuthService.shared.session else {
                throw NSError(domain: "ProfileViewModel", code: 401, userInfo: [NSLocalizedDescriptionKey: "No active session"])
            }
            let userId = session.user.id
            
            async let followersTask = relationshipService.fetchFollowers(for: userId)
            async let followingTask = relationshipService.fetchFollowing(for: userId)
            
            let (fetchedFollowers, fetchedFollowing) = try await (followersTask, followingTask)
            
            await MainActor.run {
                self.followers = fetchedFollowers
                self.following = fetchedFollowing
                self.followerCount = fetchedFollowers.count
                self.followingCount = fetchedFollowing.count
                self.hasLoadedFollowerInfo = true
                print("✅ Loaded \(fetchedFollowers.count) followers, \(fetchedFollowing.count) following")
            }
        } catch {
            await MainActor.run {
                self.error = error
            }
        }
    }
    
    /// Enhanced addFavoriteSong with duplicate prevention
    func addFavoriteSong(_ song: Song) async {
        do {
            // ✅ ENHANCED: Check if we already have this song or a similar one
            let existingSongs = try await musicService.findExistingSongs(
                title: song.title,
                artist: song.artist
            )
            
            // If we found an existing song, use that instead of the new one
            let songToAdd: Song
            if let existingSong = existingSongs.first {
                print("🎵 [ProfileViewModel] Found existing song, using that instead: \(existingSong.title)")
                songToAdd = existingSong
            } else {
                print("🎵 [ProfileViewModel] Adding new song: \(song.title)")
                songToAdd = song
            }
            
            try await musicService.addFavoriteSong(songToAdd)
            await fetchFavorites()
        } catch {
            self.error = error
            print("Error adding favorite song: \(error)")
        }
    }
    
    func addFavoriteAlbum(_ album: Album) async {
        // Optimistic update: Add to UI immediately
        if !favoriteAlbums.contains(where: { $0.id == album.id }) {
            favoriteAlbums.insert(album, at: 0) // Insert at start so newest favorite appears first
        }
        
        // Background database operation
        do {
            try await musicService.addFavoriteAlbum(album)
            // Success - no need to revert
        } catch {
            // Revert optimistic update on failure
            favoriteAlbums.removeAll { $0.id == album.id }
            self.error = error
        }
    }
    
    func addFavoriteArtist(_ artist: String) async {
        // Optimistic update: Add to UI immediately
        if !favoriteArtists.contains(artist) {
            favoriteArtists.insert(artist, at: 0) // Insert at start so newest favorite appears first
        }
        
        // Background database operation
        do {
            try await musicService.addFavoriteArtist(artist)
            // Success - no need to revert
        } catch {
            // Revert optimistic update on failure
            favoriteArtists.removeAll { $0 == artist }
            self.error = error
        }
    }
    
    func removeFavoriteSong(_ song: Song) async {
        // Optimistic update: Remove from UI immediately
        let originalSongs = favoriteSongs
        favoriteSongs.removeAll { $0.id == song.id }
        
        // Background database operation
        do {
            try await musicService.removeFavoriteSong(song)
            // Success - no need to revert
        } catch {
            // Revert optimistic update on failure
            favoriteSongs = originalSongs
            self.error = error
            print("Error removing favorite song: \(error)")
        }
    }
    
    func removeFavoriteAlbum(_ album: Album) async {
        // Optimistic update: Remove from UI immediately
        let originalAlbums = favoriteAlbums
        favoriteAlbums.removeAll { $0.id == album.id }
        
        // Background database operation
        do {
            try await musicService.removeFavoriteAlbum(album)
            // Success - no need to revert
        } catch {
            // Revert optimistic update on failure
            favoriteAlbums = originalAlbums
            self.error = error
            print("Error removing favorite album: \(error)")
        }
    }
    
    func removeFavoriteArtist(_ artist: String) async {
        // Optimistic update: Remove from UI immediately
        let originalArtists = favoriteArtists
        favoriteArtists.removeAll { $0 == artist }
        
        // Background database operation
        do {
            try await musicService.removeFavoriteArtist(artist)
            // Success - no need to revert
        } catch {
            // Revert optimistic update on failure
            favoriteArtists = originalArtists
            self.error = error
            print("Error removing favorite artist: \(error)")
        }
    }
    
    // Save profile with image, bio, website links, and name
    func saveProfile(name: String, profileImage: UIImage?, bio: String, websiteLinks: [String], authViewModel: AuthViewModel) async {
        isLoading = true
        defer { isLoading = false }
        do {
            var avatarUrl: String? = nil
            if let image = profileImage {
                avatarUrl = try await profileService.uploadProfileImage(image)
            }
            
            // Get current profile to preserve existing data
            guard let currentUser = try? await profileService.fetchCurrentUserProfileAsync() else {
                throw NSError(domain: "Profile", code: 404, userInfo: [NSLocalizedDescriptionKey: "User not found"])
            }
            
            // Create updated profile with all fields
            let updatedProfile = Profile(
                id: currentUser.id,
                username: currentUser.username,
                display_name: name,
                avatar_url: avatarUrl ?? currentUser.avatar_url,
                bio: bio,
                created_at: currentUser.created_at,
                theme_preference: currentUser.theme_preference,
                notification_settings: currentUser.notification_settings,
                privacy_settings: currentUser.privacy_settings,
                website_links: websiteLinks.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
                name: currentUser.name,
                provider: currentUser.provider,
                password: currentUser.password
            )
            
            try await profileService.updateProfile(updatedProfile)
            try await fetchUserProfile()
            await authViewModel.refreshUser()
        } catch {
            self.error = error
        }
    }
    
    func searchArtists(query: String) async throws -> [String] {
        // Always use SpotifyService for global search
        return try await SpotifyService.shared.searchArtists(query: query)
    }
    
    func searchSongs(query: String) async throws -> [Song] {
        // Always use SpotifyService for global search
        return try await SpotifyService.shared.searchSongs(query: query)
    }

    func searchAlbums(query: String) async throws -> [Album] {
        // Always use SpotifyService for global search
        return try await SpotifyService.shared.searchAlbums(query: query)
    }
    
    func performSongSearch(query: String) {
        songSearchTask?.cancel()
        guard !query.isEmpty else { debouncedSongResults = []; searchError = nil; return }
        isSearchingSongs = true
        searchError = nil
        songSearchTask = Task { [weak self] in
            do {
                let results = try await self?.searchSongs(query: query) ?? []
                if !Task.isCancelled {
                    await MainActor.run {
                        self?.debouncedSongResults = results
                        self?.isSearchingSongs = false
                        self?.searchError = nil
                    }
                }
            } catch {
                let errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run {
                    self?.debouncedSongResults = []
                    self?.isSearchingSongs = false
                    self?.searchError = errorMessage
                }
            }
        }
    }
    
    func performAlbumSearch(query: String) {
        albumSearchTask?.cancel()
        guard !query.isEmpty else { debouncedAlbumResults = []; searchError = nil; return }
        isSearchingAlbums = true
        searchError = nil
        albumSearchTask = Task { [weak self] in
            do {
                let results = try await self?.searchAlbums(query: query) ?? []
                if !Task.isCancelled {
                    await MainActor.run {
                        self?.debouncedAlbumResults = results
                        self?.isSearchingAlbums = false
                        self?.searchError = nil
                    }
                }
            } catch {
                let errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run {
                    self?.debouncedAlbumResults = []
                    self?.isSearchingAlbums = false
                    self?.searchError = errorMessage
                }
            }
        }
    }
    
    func performArtistSearch(query: String) {
        artistSearchTask?.cancel()
        guard !query.isEmpty else { debouncedArtistResults = []; searchError = nil; return }
        isSearchingArtists = true
        searchError = nil
        artistSearchTask = Task { [weak self] in
            do {
                let results = try await self?.searchArtists(query: query) ?? []
                if !Task.isCancelled {
                    await MainActor.run {
                        self?.debouncedArtistResults = results
                        self?.isSearchingArtists = false
                        self?.searchError = nil
                    }
                }
            } catch {
                let errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run {
                    self?.debouncedArtistResults = []
                    self?.isSearchingArtists = false
                    self?.searchError = errorMessage
                }
            }
        }
    }
    
    // Create a new profile if one does not exist
    func createProfile(name: String, bio: String, image: UIImage?) async {
        isLoading = true
        defer { isLoading = false }
        
        guard let _ = try? await ProfileService.shared.getCurrentUserId() else {
            self.error = NSError(domain: "Profile", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
            return
        }
        
        do {
            var avatarUrl: String? = nil
            if let image = image {
                avatarUrl = try await profileService.uploadProfileImage(image)
            }
            
            let newProfile = Profile(
                id: Foundation.UUID().uuidString,
                username: name,
                display_name: name,
                avatar_url: avatarUrl,
                bio: bio,
                created_at: ISO8601DateFormatter().string(from: Date()),
                theme_preference: nil,
                notification_settings: nil,
                privacy_settings: nil,
                website_links: nil,
                name: name,
                provider: nil,
                password: nil
            )
            
            try await profileService.createProfile(newProfile)
            try await fetchUserProfile()
        } catch {
            self.error = error
        }
    }
    
    func updateProfile(_ profile: Profile) {
        Task {
            do {
                try await profileService.updateProfile(profile)
                try await fetchUserProfile()
            } catch {
                self.error = error
            }
        }
    }
    
    // MARK: - Review Operations (Migrated to ReviewManager)
    // These operations are now handled by ReviewManager.shared
    // Use ReviewManager directly in views for better error handling and loading states
    
    // Convenience methods that delegate to ReviewManager for backward compatibility
    func deleteSongReview(_ song: Song) async {
        do {
            try await ReviewManager.shared.deleteReview(for: song)
            // Optimistically remove from favorites list
            favoriteSongs.removeAll { $0.id == song.id }
        } catch {
            self.error = error
            print("Error deleting song review: \(error)")
        }
    }
    
    func deleteAlbumReview(_ album: Album) async {
        do {
            try await ReviewManager.shared.deleteReview(for: album)
            // Optimistically remove from favorites list
            favoriteAlbums.removeAll { $0.id == album.id }
        } catch {
            self.error = error
            print("Error deleting album review: \(error)")
        }
    }
    
    func deleteArtistReview(_ artist: String) async {
        do {
            try await ReviewManager.shared.deleteReview(for: artist)
            // Optimistically remove from favorites list
            favoriteArtists.removeAll { $0 == artist }
        } catch {
            self.error = error
            print("Error deleting artist review: \(error)")
        }
    }
    
    func updateSongReview(_ song: Song, review: String) async {
        do {
            try await ReviewManager.shared.updateReview(for: song, review: review)
        } catch {
            self.error = error
            print("Error updating song review: \(error)")
        }
    }
    
    func updateSongRating(_ song: Song, rating: Int) async {
        do {
            try await ReviewManager.shared.updateRating(for: song, rating: rating)
        } catch {
            self.error = error
            print("Error updating song rating: \(error)")
        }
    }
    
    func getSongReview(_ song: Song) async -> String? {
        return await ReviewManager.shared.getReview(for: song)
    }
    
    func getSongRating(_ song: Song) async -> Int? {
        return await ReviewManager.shared.getRating(for: song)
    }
    
    func updateAlbumReview(_ album: Album, review: String) async {
        do {
            try await ReviewManager.shared.updateReview(for: album, review: review)
        } catch {
            self.error = error
            print("Error updating album review: \(error)")
        }
    }
    
    func updateAlbumRating(_ album: Album, rating: Int) async {
        do {
            try await ReviewManager.shared.updateRating(for: album, rating: rating)
        } catch {
            self.error = error
            print("Error updating album rating: \(error)")
        }
    }
    
    func getAlbumReview(_ album: Album) async -> String? {
        return await ReviewManager.shared.getReview(for: album)
    }
    
    func getAlbumRating(_ album: Album) async -> Int? {
        return await ReviewManager.shared.getRating(for: album)
    }
    
    func updateArtistReview(_ artist: String, review: String) async {
        do {
            try await ReviewManager.shared.updateReview(for: artist, review: review)
        } catch {
            self.error = error
            print("Error updating artist review: \(error)")
        }
    }
    
    func updateArtistRating(_ artist: String, rating: Int) async {
        do {
            try await ReviewManager.shared.updateRating(for: artist, rating: rating)
        } catch {
            self.error = error
            print("Error updating artist rating: \(error)")
        }
    }
    
    func getArtistReview(_ artist: String) async -> String? {
        return await ReviewManager.shared.getReview(for: artist)
    }
    
    func getArtistRating(_ artist: String) async -> Int? {
        return await ReviewManager.shared.getRating(for: artist)
    }
    
    // Force refresh methods for when you actually want to reload
    func forceRefreshProfile() async {
        print("🔄 Force refreshing profile data")
        hasLoadedProfile = false
        await fetchData()
    }
    
    func forceRefreshFavorites() async {
        print("🔄 Force refreshing favorites")
        hasLoadedFavorites = false
        await fetchFavorites()
    }
    
    func forceRefreshFollowerInfo() async {
        print("🔄 Force refreshing follower info")
        hasLoadedFollowerInfo = false
        await fetchFollowerInfo()
    }
    
    func forceRefreshAll() async {
        print("🔄 Force refreshing all data")
        hasLoadedProfile = false
        hasLoadedFavorites = false
        hasLoadedFollowerInfo = false
        await fetchData()
        await fetchFollowerInfo()
    }
    
    // MARK: - Privacy & Notification Settings
    
    func updatePrivacySettings(_ privacySettings: PrivacySettings) async {
        do {
            try await profileService.updatePrivacySettings(privacySettings)
            // Update the local user object
            if var updatedUser = user {
                updatedUser.privacy_settings = privacySettings
                await MainActor.run {
                    self.user = updatedUser
                }
            }
        } catch {
            await MainActor.run {
                self.error = error
            }
        }
    }
    
    func updateNotificationSettings(_ notificationSettings: NotificationSettings) async {
        do {
            try await profileService.updateNotificationSettings(notificationSettings)
            // Update the local user object
            if var updatedUser = user {
                updatedUser.notification_settings = notificationSettings
                await MainActor.run {
                    self.user = updatedUser
                }
            }
        } catch {
            await MainActor.run {
                self.error = error
            }
        }
    }
} 

