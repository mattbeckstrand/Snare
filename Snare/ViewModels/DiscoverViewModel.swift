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
    @Published var searchScope: SearchScope = .music
    @Published var userSearchResults: [Profile] = []
    
    // New: Popular this week data
    @Published var popularSongs: [PopularSong] = []
    @Published var popularAlbums: [PopularAlbum] = []
    @Published var isLoadingPopular = false
    
    // New: Daily popular data
    @Published var mostListenedToday: [PopularSongDaily] = []
    @Published var mostReviewedToday: [PopularSongDaily] = []
    @Published var mostLikedReviewToday: MostLikedReview? = nil
    @Published var isLoadingDaily = false
    
    private var currentUserID: UUID?
    private let appleMusicService = AppleMusicService.shared
    private let supabaseService = SupabaseService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private let relationshipService = RelationshipService.shared
    
    // Track if initial data has been loaded
    private var hasLoadedInitialData = false
    
    let genres = ["All", "Pop", "Rock", "Hip-Hop", "Electronic", "R&B", "Country", "Jazz", "Classical", "Indie", "Metal"]
    
    enum SearchScope: String, CaseIterable {
        case music = "Music"
        case people = "People"
    }
    
    private init() {
        print("🎯 DiscoverViewModel.shared initialized")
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
        
        print("🔄 [DiscoverViewModel] Pull-to-refresh triggered – refreshing content…")
        isLoading = true
        error = nil
        
        // Run requests sequentially to avoid overwhelming the database
        await fetchRecentlyPlayed()
        await fetchFollowingActivity()
        await fetchPopularContent()
        
        // Mock trending albums for demo
        trendingAlbums = []
        
        isLoading = false
        
        print("✅ [DiscoverViewModel] Refresh complete")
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
        // Fetch weekly popular first, then daily popular (sequential to avoid too many concurrent requests)
        await fetchWeeklyPopular()
        await fetchDailyPopular()
    }
    
    private func fetchWeeklyPopular() async {
        // Prevent multiple simultaneous popular content fetches
        guard !isLoadingPopular else { return }
        
        isLoadingPopular = true
        
        do {
            // Get popular songs based on listening frequency
            let popularSongsData = try await fetchPopularSongs()
            let popularAlbumsData = try await fetchPopularAlbums()
            
            self.popularSongs = popularSongsData
            self.popularAlbums = popularAlbumsData
        } catch {
            print("Failed to fetch popular content: \(error)")
            // On error, keep existing data rather than clearing it
        }
        
        isLoadingPopular = false
    }
    
    private func fetchDailyPopular() async {
        // Prevent multiple simultaneous daily content fetches
        guard !isLoadingDaily else { return }
        
        isLoadingDaily = true
        
        do {
            // Fetch sequentially to avoid too many concurrent requests
            
            // Fetch most listened songs today (with counts)
            let listenedSongCounts = try await supabaseService.fetchMostListenedSongsToday(limit: 10)
            
            // Fetch most reviewed songs today (with counts)
            let reviewedSongCounts = try await supabaseService.fetchMostReviewedSongsToday(limit: 10)

            let listenedSongs = listenedSongCounts.map { $0.song }
            let reviewedSongs = reviewedSongCounts.map { $0.song }
            
            // Fetch friends who listened to these songs today (24 hours)
            let allSongIds = Array(Set(listenedSongs.map { $0.id } + reviewedSongs.map { $0.id }))
            let friendsWhoListened = try await supabaseService.fetchFriendsWhoListenedToSongs(allSongIds, timeWindow: 24)
            
            // Create enhanced daily popular songs
            let listenedSongsDaily = listenedSongCounts.map { pair in
                PopularSongDaily(
                    song: pair.song,
                    friendsWhoListened: friendsWhoListened[pair.song.id] ?? [],
                    metricCount: pair.count
                )
            }
            
            let reviewedSongsDaily = reviewedSongCounts.map { pair in
                PopularSongDaily(
                    song: pair.song,
                    friendsWhoListened: friendsWhoListened[pair.song.id] ?? [],
                    metricCount: pair.count
                )
            }
            
            // Fetch most liked review today
            let likedReview = try await supabaseService.fetchMostLikedReviewToday()
            
            await MainActor.run {
                self.mostListenedToday = listenedSongsDaily
                self.mostReviewedToday = reviewedSongsDaily
                self.mostLikedReviewToday = likedReview

                print("🔢 [DiscoverVM] Most Listened order after assignment:")
                for (index, item) in self.mostListenedToday.enumerated() {
                    print("   \(index + 1). \(item.song.title)")
                }
            }
            
            print("✅ [DiscoverViewModel] Fetched daily popular content - Listened: \(listenedSongsDaily.count), Reviewed: \(reviewedSongsDaily.count), Liked Review: \(likedReview != nil)")
            
        } catch {
            print("⚠️ [DiscoverViewModel] Failed to fetch daily popular content: \(error)")
            // Handle cancellation specifically
            if let urlError = error as? URLError, urlError.code == .cancelled {
                print("Daily popular request was cancelled, keeping existing data")
            }
            // On error, keep existing data rather than clearing it
        }
        
        isLoadingDaily = false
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
        // Similar logic for albums - aggregate by album
        // For now, return empty array as a placeholder
        return []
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
            print("Failed to fetch recently played: \(error)")
            // Don't clear data on cancellation errors, keep existing data
            if let urlError = error as? URLError, urlError.code == .cancelled {
                print("Request was cancelled, keeping existing data")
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
            print("Failed to fetch following activity: \(error)")
            // Don't clear data on cancellation errors, keep existing data
            if let urlError = error as? URLError, urlError.code == .cancelled {
                print("Following activity request was cancelled, keeping existing data")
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
            switch searchScope {
            case .music:
                await searchMusic(query: query)
            case .people:
                await searchUsers(query: query)
            }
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
        print("[DiscoverViewModel] Searching for users with query: '\(query)'")
        do {
            let users = try await relationshipService.searchUsers(query: query)
            await MainActor.run {
                print("[DiscoverViewModel] Found \(users.count) users.")
                self.userSearchResults = users
            }
        } catch {
            print("[DiscoverViewModel] Error searching for users: \(error.localizedDescription)")
            await MainActor.run {
                self.error = "Search failed: \(error.localizedDescription)"
            }
        }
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

 