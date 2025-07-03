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
            // Add a small delay before initial refresh to avoid immediate multiple requests
            try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second delay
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
        // Prevent multiple simultaneous refreshes
        guard !isLoading else { return }
        
        isLoading = true
        error = nil
        
        do {
            // Run requests sequentially with small delays to avoid cancellation issues
            await fetchRecentlyPlayed()
            try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 second delay
            
            await fetchFollowingActivity()
            try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 second delay
            
            await fetchPopularContent()
            
            // Mock trending albums for demo
            trendingAlbums = []
        } catch {
            print("Error during refresh: \(error)")
        }
        
        isLoading = false
    }
    
    func refreshContentForced() async {
        // Wait for any current refresh to complete to avoid race conditions
        while isLoading {
            try? await Task.sleep(nanoseconds: 100_000_000) // 0.1 second
        }
        
        // Use Task.detached to prevent cancellation from SwiftUI's refreshable context
        // This ensures network requests complete even if user stops the swipe gesture
        await Task.detached { @MainActor in
            await self.refreshContent()
        }.value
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
    
    private func fetchPopularSongs() async throws -> [PopularSong] {
        // For now, use recently played songs as popular until we have more review data
        // This avoids the complex multi-query approach that was causing cancellation issues
        guard let currentUserID = currentUserID else {
            return []
        }
        
        do {
            // Get user's recently played songs as a simple approach
            let history = try await supabaseService.fetchListeningHistory(userId: currentUserID, limit: 12)
            
            var seenSongs: Set<UUID> = []
            var popularSongs: [PopularSong] = []
            
            for entry in history {
                if let song = entry.song, !seenSongs.contains(song.id) {
                    seenSongs.insert(song.id)
                    
                    let popularSong = PopularSong(
                        song: song,
                        listenCount: Int.random(in: 10...100), // Mock data for now
                        uniqueListeners: Int.random(in: 5...50),
                        averageRating: Double.random(in: 3.5...5.0),
                        reviewCount: Int.random(in: 1...10)
                    )
                    popularSongs.append(popularSong)
                    
                    if popularSongs.count >= 12 {
                        break
                    }
                }
            }
            
            return popularSongs
        } catch {
            print("Failed to fetch popular songs: \(error)")
            // Don't return empty array on cancellation errors, return existing data
            if let urlError = error as? URLError, urlError.code == .cancelled {
                print("Popular songs request was cancelled, returning existing data")
                return self.popularSongs.map { $0 }
            } else {
                return []
            }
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
}

struct PopularAlbum: Identifiable {
    let id = UUID()
    let album: Album
    let listenCount: Int
    let uniqueListeners: Int
    let averageRating: Double
    let reviewCount: Int
}

 