import Foundation
import SwiftUI

@MainActor
class ProfileViewModel: ObservableObject {
    @Published var user: User?
    @Published var userActivities: [ListeningHistory]?
    @Published var platformConnections: [PlatformConnection] = []
    @Published var favoriteSongs: [Song] = []
    @Published var favoriteAlbums: [Album] = []
    @Published var showingActivitySheet = false
    @Published var isLoading = false
    @Published var error: Error?
    
    private let supabaseService: SupabaseService
    
    init(supabaseService: SupabaseService = .shared) {
        self.supabaseService = supabaseService
    }
    
    func fetchUserProfile() async {
        isLoading = true
        defer { isLoading = false }
        
        do {
            user = try await supabaseService.fetchCurrentUserProfileAsync()
            // Fetch favorite songs and albums
            await fetchFavorites()
        } catch {
            self.error = error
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
            // First upload the image if provided
            var avatarUrl: String? = nil
            if let image = image {
                avatarUrl = try await supabaseService.uploadProfileImage(image)
            }
            
            // Update the user profile
            try await supabaseService.updateUserProfile(
                name: name,
                bio: bio,
                avatarUrl: avatarUrl
            )
            
            // Refresh the user data
            await fetchUserProfile()
        } catch {
            self.error = error
        }
    }
    
    private func fetchFavorites() async {
        do {
            // Implement these methods in SupabaseService
            favoriteSongs = try await supabaseService.getFavoriteSongs()
            favoriteAlbums = try await supabaseService.getFavoriteAlbums()
        } catch {
            self.error = error
        }
    }
    
    func addFavoriteSong(_ song: Song) async {
        do {
            try await supabaseService.addFavoriteSong(song)
            await fetchFavorites()
        } catch {
            self.error = error
        }
    }
    
    func addFavoriteAlbum(_ album: Album) async {
        do {
            try await supabaseService.addFavoriteAlbum(album)
            await fetchFavorites()
        } catch {
            self.error = error
        }
    }
    
    func removeFavoriteSong(_ song: Song) async {
        do {
            try await supabaseService.removeFavoriteSong(song)
            await fetchFavorites()
        } catch {
            self.error = error
        }
    }
    
    func removeFavoriteAlbum(_ album: Album) async {
        do {
            try await supabaseService.removeFavoriteAlbum(album)
            await fetchFavorites()
        } catch {
            self.error = error
        }
    }
} 