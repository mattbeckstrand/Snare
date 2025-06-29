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
    @Published var friendsActivity: [ListeningHistory] = []
    @Published var selectedGenre: String? = nil
    @Published var isLoading = false
    @Published var error: Error? = nil
    @Published var searchText: String = ""
    @Published var searchResults: [Song] = []
    @Published var isSearching = false
    @Published var showingSearch = false
    
    private var currentUserID: UUID?
    private let appleMusicService = AppleMusicService.shared
    private let supabaseService = SupabaseService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    
    let genres = ["All", "Pop", "Rock", "Hip-Hop", "Electronic", "R&B", "Country", "Jazz", "Classical", "Indie", "Metal"]
    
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
        await fetchFriendsActivity()
        
        // Mock trending albums for demo
        trendingAlbums = []
        
        isLoading = false
    }
    
    func selectGenre(_ genre: String?) {
        selectedGenre = genre
        Task {
            await fetchRecentlyPlayed()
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
            print("Failed to fetch recently played: \(error)")
            recentlyPlayed = []
        }
    }
    
    @MainActor
    private func fetchFriendsActivity() async {
        do {
            friendsActivity = try await supabaseService.fetchFriendsListeningActivityAsync()
        } catch {
            print("Failed to fetch friends activity: \(error)")
            // Don't set error for friends activity failure, just use empty array
            friendsActivity = []
        }
    }
    
    func searchMusic(query: String) {
        guard !query.isEmpty else {
            searchResults = []
            return
        }
        
        isSearching = true
        Task {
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
                    self.isSearching = false
                }
            } catch {
                await MainActor.run {
                    self.isSearching = false
                    self.error = error
                }
            }
        }
    }
} 