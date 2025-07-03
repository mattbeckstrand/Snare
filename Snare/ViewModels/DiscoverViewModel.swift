import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class DiscoverViewModel: ObservableObject {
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
    
    private var currentUserID: UUID?
    private let appleMusicService = AppleMusicService.shared
    private let supabaseService = SupabaseService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private let relationshipService = RelationshipService.shared
    
    let genres = ["All", "Pop", "Rock", "Hip-Hop", "Electronic", "R&B", "Country", "Jazz", "Classical", "Indie", "Metal"]
    
    enum SearchScope: String, CaseIterable {
        case music = "Music"
        case people = "People"
    }
    
    init() {
        Task {
            await loadCurrentUser()
            await refreshContent()
        }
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
        isLoading = true
        error = nil
        
        // Fetch recently played tracks
        await fetchRecentlyPlayed()
        await fetchFollowingActivity()
        await fetchPopularContent()
        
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
        isLoadingPopular = true
        
        do {
            // Get popular songs based on listening frequency
            let popularSongsData = try await fetchPopularSongs()
            let popularAlbumsData = try await fetchPopularAlbums()
            
            await MainActor.run {
                self.popularSongs = popularSongsData
                self.popularAlbums = popularAlbumsData
                self.isLoadingPopular = false
            }
        } catch {
            print("Failed to fetch popular content: \(error)")
            await MainActor.run {
                self.isLoadingPopular = false
            }
        }
    }
    
    private func fetchPopularSongs() async throws -> [PopularSong] {
        do {
            // Get all song favorites and filter for ones with reviews in Swift
            let allFavorites = try await supabaseService.client.database
                .from("user_favorites")
                .select("*")
                .eq("item_type", value: "song")
                .order("created_at", ascending: false)
                .limit(50)
                .execute()
                .value as [UserFavorite]
            
            // Filter for favorites that have reviews and get the songs
            let favoritesWithReviews = allFavorites.filter { favorite in
                return favorite.review != nil && !(favorite.review?.isEmpty ?? true)
            }
            
            // Get unique song IDs
            let songIds = Array(Set(favoritesWithReviews.compactMap { UUID(uuidString: $0.item_id) }))
            
            // Fetch the actual songs
            let songs = try await supabaseService.client.database
                .from("songs")
                .select("*")
                .in("id", values: songIds.map { $0.uuidString })
                .execute()
                .value as [Song]
            
            // Create a song lookup dictionary
            let songLookup = Dictionary(uniqueKeysWithValues: songs.map { ($0.id, $0) })
            
            // Group by song and count engagement
            var songData: [UUID: (song: Song, reviewCount: Int, userIds: Set<String>)] = [:]
            
            for favorite in favoritesWithReviews {
                if let songId = UUID(uuidString: favorite.item_id),
                   let song = songLookup[songId] {
                    let userId = favorite.user_id
                    
                    if var existing = songData[songId] {
                        existing.reviewCount += 1
                        existing.userIds.insert(userId)
                        songData[songId] = existing
                    } else {
                        songData[songId] = (song: song, reviewCount: 1, userIds: Set([userId]))
                    }
                }
            }
            
            // Convert to PopularSong and sort by engagement
            return songData.values
                .sorted { $0.reviewCount > $1.reviewCount }
                .prefix(12)
                .map { item in
                    PopularSong(
                        song: item.song,
                        listenCount: item.reviewCount * 3, // Estimate listens from reviews
                        uniqueListeners: item.userIds.count,
                        averageRating: 4.2, // We'll calculate this properly later
                        reviewCount: item.reviewCount
                    )
                }
        } catch {
            print("Failed to fetch popular songs: \(error)")
            return []
        }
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
            recentlyPlayed = []
        }
    }
    
    @MainActor
    private func fetchFollowingActivity() async {
        do {
            followingActivity = try await supabaseService.fetchFollowingListeningActivity()
        } catch {
            print("Failed to fetch following activity: \(error)")
            // Don't set error for activity failure, just use empty array
            followingActivity = []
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
}

struct PopularAlbum: Identifiable {
    let id = UUID()
    let album: Album
    let listenCount: Int
    let uniqueListeners: Int
    let averageRating: Double
    let reviewCount: Int
}

 