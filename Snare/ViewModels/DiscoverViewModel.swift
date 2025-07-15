import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class DiscoverViewModel: ObservableObject {
    static let shared = DiscoverViewModel()
    
    @Published var recommendations: [Song] = []
    @Published var recentlyPlayed: [Song] = []
    @Published var trendingAlbums: [Album] = []
    @Published var followingActivity: [ListeningHistory] = []
    @Published var selectedGenre: String? = nil
    @Published var isLoading = false
    @Published var error: String? = nil
    @Published var searchText: String = ""
    @Published var searchResults: [Song] = []
    @Published var isSearching: Bool = false
    @Published var showingSearch: Bool = false
    @Published var searchFilter: SearchFilter = .all
    @Published var userSearchResults: [Profile] = []
    @Published var tastemakers: [Tastemaker] = []
    
    // New: Popular this week data
    @Published var popularSongs: [PopularSong] = []
    @Published var popularAlbums: [PopularAlbum] = []
    
    // New: Daily popular data
    @Published var mostListenedToday: [PopularSongDaily] = []
    @Published var mostReviewedToday: [PopularSongDaily] = []
    @Published var mostLikedReviewToday: MostLikedReview? = nil

    // New releases albums
    @Published var newReleases: [Album] = []
    
    private var currentUserID: UUID?
    private let appleMusicService = AppleMusicService.shared
    private let supabaseService = SupabaseService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private let relationshipService = RelationshipService.shared
    
    // Track if initial data has been loaded
    private var hasLoadedInitialData = false
    
    let genres = ["All", "Pop", "Rock", "Hip-Hop", "Electronic", "R&B", "Country", "Jazz", "Classical", "Indie", "Metal"]
    
    enum SearchFilter: String, CaseIterable {
        case all = "All"
        case music = "Music"
        case people = "People"
    }
    
    private init() {
    }
    
    func loadInitialDataIfNeeded() async {
        guard !hasLoadedInitialData else { return }
        
        await loadCurrentUser()
        await refreshContent()
        hasLoadedInitialData = true
    }
    
    func loadCurrentUser() async {
        do {
            let userId = try await ProfileService.shared.getCurrentUserId()
            await MainActor.run {
                self.currentUserID = userId
            }
        } catch {
            await MainActor.run {
                self.currentUserID = nil
            }
        }
    }
    
    func refreshContent() async {
        // Prevent multiple simultaneous refreshes
        guard !isLoading else { return }
        
        isLoading = true
        error = nil
        
        // Run requests sequentially to avoid overwhelming the database
        await fetchTastemakers()
        await fetchRecentlyPlayed()
        await fetchFollowingActivity()
        await fetchPopularContent()
        await fetchNewReleases()
        
        // Mock trending albums for demo
        trendingAlbums = []
        
        isLoading = false
        
    }
    

    
    func selectGenre(_ genre: String?) {
        selectedGenre = genre
        Task {
            await fetchRecentlyPlayed()
            await fetchPopularContent()
        }
    }
    
    // New: Fetch popular content
    @MainActor
    private func fetchPopularContent() async {
        // Fetch daily popular first, then weekly popular (sequential to avoid too many concurrent requests)
        await fetchDailyPopular()
        await fetchWeeklyPopular()
    }
    
    private func fetchWeeklyPopular() async {
        do {
            // Get popular songs based on listening frequency
            let popularSongsData = try await fetchPopularSongs()
            let popularAlbumsData = try await fetchPopularAlbums()
            
            self.popularSongs = popularSongsData
            self.popularAlbums = popularAlbumsData
        } catch {
            // On error, keep existing data rather than clearing it
        }
    }
    
    // MARK: - New Releases
    private func fetchNewReleases() async {
        do {
            let albums = try await DiscoveryService.shared.fetchNewReleases(limit: 12)
            
            await MainActor.run {
                self.newReleases = Array(albums.prefix(6))
                // print("✅ New releases updated: \(self.newReleases.count) albums")
            }
        } catch {
            // Silent failure keeps previous data
            // print("❌ Failed to fetch new releases: \(error)")
        }
    }
    
    private func fetchDailyPopular() async {
        do {
            // Fetch sequentially to avoid too many concurrent requests
            
            // Fetch most listened songs this week (with counts)
            let listenedSongCounts = try await supabaseService.fetchMostListenedSongsThisWeek(limit: 10)
            
            // Fetch most reviewed songs this week (with counts)
            let reviewedSongCounts = try await supabaseService.fetchMostReviewedSongsThisWeek(limit: 10)

            let listenedSongs = listenedSongCounts.map { $0.song }
            let reviewedSongs = reviewedSongCounts.map { $0.song }
            
            // Fetch friends who listened and reviewed these songs this week (168 hours)
            let listenedSongIds = listenedSongs.map { $0.id }
            let reviewedSongIds = reviewedSongs.map { $0.id }

            let friendsWhoListened = try await supabaseService.fetchFriendsWhoListenedToSongs(listenedSongIds, timeWindow: 168)
            let friendsWhoReviewed = try await supabaseService.fetchFriendsWhoReviewedSongs(reviewedSongIds, timeWindow: 168)
            
            // Create enhanced weekly popular songs
            let listenedSongsWeekly = listenedSongCounts.map { pair in
                PopularSongDaily(
                    song: pair.song,
                    friendsWhoListened: friendsWhoListened[pair.song.id] ?? [],
                    metricCount: pair.count
                )
            }
            
            let reviewedSongsWeekly = reviewedSongCounts.map { pair in
                PopularSongDaily(
                    song: pair.song,
                    friendsWhoListened: friendsWhoReviewed[pair.song.id] ?? [],
                    metricCount: pair.count
                )
            }
            
            // Fetch most liked review this week
            let likedReview = try await supabaseService.fetchMostLikedReviewThisWeek()
            
            await MainActor.run {
                self.mostListenedToday = listenedSongsWeekly
                self.mostReviewedToday = reviewedSongsWeekly
                self.mostLikedReviewToday = likedReview

                for (index, item) in self.mostListenedToday.enumerated() {
                }
            }
            
            
        } catch {
            // Handle cancellation specifically
            if let urlError = error as? URLError, urlError.code == .cancelled {
            }
            // On error, keep existing data rather than clearing it
        }
    }
    
    private func fetchTastemakers() async {
        do {
            let profiles = try await ProfileService.shared.fetchTastemakers()
            
            let tastemakers = await withTaskGroup(of: Tastemaker.self, returning: [Tastemaker].self) { group in
                for profile in profiles {
                    group.addTask {
                        async let lastListenedSong = ListeningHistoryService.shared.fetchLastListenedSong(for: profile.id)
                        async let latestDiscovery = DiscoveryService.shared.fetchLatestDiscovery(for: profile.id)
                        
                        let (song, discovery) = await (lastListenedSong, latestDiscovery)
                        
                        return Tastemaker(profile: profile, lastListenedSong: song, latestDiscovery: discovery)
                    }
                }
                
                var results = [Tastemaker]()
                for await result in group {
                    results.append(result)
                }
                return results
            }
            
            await MainActor.run {
                self.tastemakers = tastemakers
            }
        } catch {
            // Handle error, maybe log it. For now, we'll just print it.
            print("Error fetching tastemakers: \(error)")
        }
    }

    private func fetchPopularSongs() async throws -> [PopularSong] {
        // Use already fetched recently played data to avoid another database call
        guard !recentlyPlayed.isEmpty else {
            return []
        }
        
        var popularSongs: [PopularSong] = []
        
        // Use the first 12 recently played songs as popular songs
        let songsToUse = Array(recentlyPlayed.prefix(12))
        let songIds = songsToUse.map { $0.id }
        
        // Fetch friends who listened to these songs in the last week (168 hours)
        let friendsWhoListened = try await supabaseService.fetchFriendsWhoListenedToSongs(songIds, timeWindow: 168)
        
        for song in songsToUse {
            let popularSong = PopularSong(
                song: song,
                listenCount: Int.random(in: 10...100), // Mock data for now
                uniqueListeners: Int.random(in: 5...50),
                averageRating: Double.random(in: 3.5...5.0),
                reviewCount: Int.random(in: 1...10),
                friendsWhoListened: friendsWhoListened[song.id] ?? []
            )
            popularSongs.append(popularSong)
        }
        
        return popularSongs
    }
    

    
    private func fetchPopularAlbums() async throws -> [PopularAlbum] {
        // Fetch popular albums from DiscoveryService
        let albums = try await DiscoveryService.shared.fetchPopularAlbums(limit: 20)
        
        // Convert Album to PopularAlbum
        return albums.map { album in
            PopularAlbum(
                album: album,
                listenCount: 0, // We don't have this data yet
                uniqueListeners: 0, // We don't have this data yet
                averageRating: 0.0, // We don't have this data yet
                reviewCount: 0 // We don't have this data yet
            )
        }
    }
    
    @MainActor
    private func fetchRecentlyPlayed() async {
        guard let currentUserID = currentUserID else {
            recentlyPlayed = []
            return
        }
        
        do {
            let history = try await supabaseService.fetchListeningHistory(userId: currentUserID, limit: 20)
            
            var uniqueSongs: [Song] = []
            var seenSongIDs = Set<UUID>()
            
            for entry in history {
                if let song = entry.song, !seenSongIDs.contains(song.id) {
                    uniqueSongs.append(song)
                    seenSongIDs.insert(song.id)
                }
            }
            
            await MainActor.run {
                self.recentlyPlayed = uniqueSongs
            }
        } catch {
            // Don't clear data on cancellation errors, keep existing data
            if let urlError = error as? URLError, urlError.code == .cancelled {
            } else {
                recentlyPlayed = []
            }
        }
    }
    
    @MainActor
    private func fetchFollowingActivity() async {
        do {
            followingActivity = try await supabaseService.fetchFollowingListeningActivity()
        } catch {
            // Don't clear data on cancellation errors, keep existing data
            if let urlError = error as? URLError, urlError.code == .cancelled {
            } else {
                followingActivity = []
            }
        }
    }
    
    func search(query: String) {
        guard !query.isEmpty else {
            self.searchResults = []
            self.userSearchResults = []
            return
        }
        
        isSearching = true
        Task {
            async let musicTask: Void = searchMusic(query: query)
            async let usersTask: Void = searchUsers(query: query)
            _ = await [musicTask, usersTask]
            
            await MainActor.run {
                self.isSearching = false
            }
        }
    }
    
    private func searchMusic(query: String) async {
        do {
            // Search both Apple Music and Spotify
            let appleResults = try await appleMusicService.searchSongs(query: query, limit: 20)
            let spotifyResults = try await SpotifyService.shared.searchSongs(query: query, limit: 20)
            
            await MainActor.run {
                // Combine and deduplicate results based on ID
                var combined = appleResults + spotifyResults
                var seen = Set<UUID>()
                combined = combined.filter { song in
                    if seen.contains(song.id) {
                        return false
                    } else {
                        seen.insert(song.id)
                        return true
                    }
                }
                self.searchResults = Array(combined.prefix(30))
            }
        } catch {
            await MainActor.run {
                self.error = "Search failed: \(error.localizedDescription)"
            }
        }
    }
    
    private func searchUsers(query: String) async {
        do {
            let users = try await relationshipService.searchUsers(query: query)
            await MainActor.run {
                self.userSearchResults = users
            }
        } catch {
            await MainActor.run {
                self.error = "Search failed: \(error.localizedDescription)"
            }
        }
    }
}

// MARK: - Array Extension for Deduplication

extension Array {
    func removingDuplicates<T: Hashable>(by keyPath: KeyPath<Element, T>) -> [Element] {
        var seen = Set<T>()
        return filter { element in
            let key = element[keyPath: keyPath]
            return seen.insert(key).inserted
        }
    }
    
    func removingDuplicates(where condition: (Element, Element) -> Bool) -> [Element] {
        var result: [Element] = []
        for element in self {
            if !result.contains(where: { condition(element, $0) }) {
                result.append(element)
            }
        }
        return result
    }
}

// MARK: - Popular Content Models

struct PopularSong: Identifiable {
    let id = UUID()
    let song: Song
    let listenCount: Int
    let uniqueListeners: Int
    let averageRating: Double
    let reviewCount: Int
    let friendsWhoListened: [Profile]
}

struct PopularAlbum: Identifiable {
    let id = UUID()
    let album: Album
    let listenCount: Int
    let uniqueListeners: Int
    let averageRating: Double
    let reviewCount: Int
}

struct PopularSongDaily: Identifiable {
    let id = UUID()
    let song: Song
    let friendsWhoListened: [Profile] // Friends who listened to this song today
    let metricCount: Int
}

 
