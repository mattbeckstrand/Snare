import Foundation
import SwiftUI
import Combine

@MainActor
class ProfileViewModel: ObservableObject {
    @Published var user: Profile?
    @Published var userActivities: [ListeningHistory]?
    @Published var platformConnections: [PlatformConnection] = []
    @Published var favoriteSongs: [Song] = []
    @Published var favoriteAlbums: [Album] = []
    @Published var favoriteArtists: [String] = []
    @Published var showingActivitySheet = false
    @Published var isLoading = false
    @Published var error: Error?
    @Published var songSearchText: String = ""
    @Published var albumSearchText: String = ""
    @Published var artistSearchText: String = ""
    @Published var debouncedSongResults: [Song] = []
    @Published var debouncedAlbumResults: [Album] = []
    @Published var debouncedArtistResults: [String] = []
    @Published var isSearchingSongs = false
    @Published var isSearchingAlbums = false
    @Published var isSearchingArtists = false
    @Published var searchError: String?
    
    private let supabaseService: SupabaseService
    private var cancellables = Set<AnyCancellable>()
    private var songSearchTask: Task<Void, Never>?
    private var albumSearchTask: Task<Void, Never>?
    private var artistSearchTask: Task<Void, Never>?
    
    init(supabaseService: SupabaseService = SupabaseService.shared) {
        self.supabaseService = supabaseService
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
    
    func fetchUserProfile() {
        Task {
            do {
                let profile = try await supabaseService.fetchCurrentUserProfileAsync()
                await MainActor.run {
                    self.user = profile
                }
            } catch {
                // Handle error silently
            }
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
                avatarUrl = try await supabaseService.uploadProfileImage(image)
            }
            guard let currentUser = try? await supabaseService.fetchCurrentUserProfileAsync() else {
                throw NSError(domain: "Profile", code: 404, userInfo: [NSLocalizedDescriptionKey: "User not found"])
            }
            let updatedProfile = Profile(
                id: currentUser.id,
                username: currentUser.username,
                display_name: name,
                avatar_url: avatarUrl ?? currentUser.avatar_url,
                bio: bio,
                created_at: ISO8601DateFormatter().string(from: Date()),
                theme_preference: nil,
                notification_settings: nil,
                privacy_settings: nil,
                website_links: nil,
                name: nil,
                photo_url: nil,
                provider: nil,
                password: nil
            )
            try await supabaseService.updateProfile(updatedProfile)
            await fetchUserProfile()
        } catch {
            self.error = error
        }
    }
    
    func fetchFavorites() async {
        do {
            favoriteSongs = try await supabaseService.getFavoriteSongs()
            favoriteAlbums = try await supabaseService.getFavoriteAlbums()
            if let currentUser = user, let userUUID = UUID(uuidString: currentUser.id) {
                favoriteArtists = try await supabaseService.getFavoriteArtists(for: userUUID)
            } else {
                favoriteArtists = []
            }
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
    
    func addFavoriteArtist(_ artist: String) async {
        do {
            // Save artist to backend (implement this in SupabaseService)
            try await supabaseService.addFavoriteArtist(artist)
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
    
    func removeFavoriteArtist(_ artist: String) async {
        do {
            try await supabaseService.removeFavoriteArtist(artist)
            await fetchFavorites()
        } catch {
            self.error = error
        }
    }
    
    // Save profile with image, bio, and website links
    func saveProfile(profileImage: UIImage?, bio: String, websiteLinks: [String]) async {
        isLoading = true
        defer { isLoading = false }
        do {
            var avatarUrl: String? = nil
            if let image = profileImage {
                avatarUrl = try await supabaseService.uploadProfileImage(image)
            }
            // Update the user profile, including website links if supported
            try await supabaseService.updateUserProfileWithLinks(
                bio: bio,
                avatarUrl: avatarUrl,
                websiteLinks: websiteLinks
            )
            await fetchUserProfile()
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
        do {
            guard let userId = try? await supabaseService.getCurrentUserId() else {
                self.error = NSError(domain: "Profile", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
                return
            }
            
            var avatarUrl: String? = nil
            if let image = image {
                avatarUrl = try await supabaseService.uploadProfileImage(image)
            }
            let newProfile = Profile(
                id: userId.uuidString,
                username: name.replacingOccurrences(of: " ", with: "").lowercased(),
                display_name: name,
                avatar_url: avatarUrl,
                bio: bio,
                created_at: ISO8601DateFormatter().string(from: Date()),
                theme_preference: nil,
                notification_settings: nil,
                privacy_settings: nil,
                website_links: nil,
                name: nil,
                photo_url: nil,
                provider: nil,
                password: nil
            )
            
            try await supabaseService.createProfile(newProfile)
            await fetchUserProfile()
        } catch {
            self.error = error
        }
    }
    
    func updateProfile(_ profile: Profile) {
        Task {
            do {
                try await supabaseService.updateProfile(profile)
                await MainActor.run {
                    self.user = profile
                }
            } catch {
                // Handle error silently
            }
        }
    }
    
    // MARK: - Review Operations
    
    func updateSongReview(_ song: Song, review: String) async {
        do {
            try await supabaseService.updateSongReview(song, review: review)
        } catch {
            self.error = error
        }
    }
    
    func updateAlbumReview(_ album: Album, review: String) async {
        do {
            try await supabaseService.updateAlbumReview(album, review: review)
        } catch {
            self.error = error
        }
    }
    
    func updateArtistReview(_ artist: String, review: String) async {
        do {
            try await supabaseService.updateArtistReview(artist, review: review)
        } catch {
            self.error = error
        }
    }
    
    func getSongReview(_ song: Song) async -> String? {
        do {
            return try await supabaseService.getSongReview(song)
        } catch {
            self.error = error
            return nil
        }
    }
    
    func getAlbumReview(_ album: Album) async -> String? {
        do {
            return try await supabaseService.getAlbumReview(album)
        } catch {
            self.error = error
            return nil
        }
    }
    
    func getArtistReview(_ artist: String) async -> String? {
        do {
            return try await supabaseService.getArtistReview(artist)
        } catch {
            self.error = error
            return nil
        }
    }
} 
