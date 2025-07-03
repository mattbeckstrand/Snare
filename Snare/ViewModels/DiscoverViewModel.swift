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
        // For now, use recently played songs as popular songs with mock data
        // In a real implementation, you'd aggregate listening history data
        do {
            // Use current user's history for now, since we can't fetch global activity with nil
            guard let currentUserID = currentUserID else {
                return createMockPopularSongs()
            }
            let history = try await supabaseService.fetchListeningHistory(userId: currentUserID, limit: 20)
            
            var songCounts: [UUID: (song: Song, count: Int)] = [:]
            
            for entry in history {
                if let song = entry.song {
                    if let existing = songCounts[song.id] {
                        songCounts[song.id] = (song: existing.song, count: existing.count + 1)
                    } else {
                        songCounts[song.id] = (song: song, count: 1)
                    }
                }
            }
            
            return songCounts.values
                .sorted { $0.count > $1.count }
                .prefix(12)
                .map { item in
                    PopularSong(
                        song: item.song,
                        listenCount: item.count,
                        uniqueListeners: Int.random(in: 50...500),
                        averageRating: Double.random(in: 3.0...5.0),
                        reviewCount: Int.random(in: 5...50)
                    )
                }
        } catch {
            // Fallback to mock data if no real data available
            return createMockPopularSongs()
        }
    }
    
    private func createMockPopularSongs() -> [PopularSong] {
        let mockSongs = [
            Song(id: UUID(), title: "Anti-Hero", artist: "Taylor Swift", album: "Midnights", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b273bb54dde68cd23e2a268ae0f5", duration: 200, genre: "Pop", releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil),
            Song(id: UUID(), title: "As It Was", artist: "Harry Styles", album: "Harry's House", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b273d47e4f90da19a4a63e318478", duration: 167, genre: "Pop", releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil),
            Song(id: UUID(), title: "Heat Waves", artist: "Glass Animals", album: "Dreamland", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b273b990c20155a96711056a95bd", duration: 238, genre: "Alternative", releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil),
            Song(id: UUID(), title: "Industry Baby", artist: "Lil Nas X", album: "MONTERO", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b273be82673b5f79d9658ec0a9fd", duration: 212, genre: "Hip-Hop", releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil),
            Song(id: UUID(), title: "Stay", artist: "The Kid LAROI", album: "F*CK LOVE 3+", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b273478b5b95d4cbb7c9c9b8fab7", duration: 141, genre: "Pop", releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil),
            Song(id: UUID(), title: "Good 4 U", artist: "Olivia Rodrigo", album: "SOUR", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b273a91c10fe9472d9bd89802e5a", duration: 178, genre: "Pop", releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil)
        ]
        
        return mockSongs.map { song in
            PopularSong(
                song: song,
                listenCount: Int.random(in: 100...1000),
                uniqueListeners: Int.random(in: 50...500),
                averageRating: Double.random(in: 3.5...5.0),
                reviewCount: Int.random(in: 10...100)
            )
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