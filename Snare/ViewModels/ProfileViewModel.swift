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
    @Published var listeningHistory: [ListeningHistory] = []
    @Published var showingActivitySheet = false
    @Published var isLoading = false
    @Published var error: Error?
    @Published var songSearchText: String = ""
    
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
    
    init(supabaseService: SupabaseService = SupabaseService.shared, profileService: ProfileService = ProfileService.shared, musicService: MusicService = MusicService.shared) {
        self.supabaseService = supabaseService
        self.profileService = profileService
        self.musicService = musicService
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
                created_at: ISO8601DateFormatter().string(from: Date()),
                theme_preference: nil,
                notification_settings: nil,
                privacy_settings: nil,
                website_links: nil,
                name: nil,
                provider: nil,
                password: nil
            )
            try await profileService.updateProfile(updatedProfile)
            try await fetchUserProfile()
        } catch {
            self.error = error
        }
    }
    
    func fetchFavorites() async {
        do {
            favoriteSongs = try await musicService.getFavoriteSongs()
            favoriteAlbums = try await musicService.getFavoriteAlbums()
            if let userId = AuthService.shared.session?.user.id {
                favoriteArtists = try await musicService.getFavoriteArtists(for: userId)
            } else {
                favoriteArtists = []
            }
        } catch {
            self.error = error
        }
    }
    
    func refreshFavoritesData() async {
        // Clear any cached data and refresh from database
        await fetchFavorites()
    }
    
    func fetchListeningHistory() async {
        print("[Debug] ProfileViewModel: Starting to fetch listening history.")
        do {
            if let userId = AuthService.shared.session?.user.id {
                print("[Debug] ProfileViewModel: Fetching listening history for userId: \(userId)")
                listeningHistory = try await supabaseService.fetchListeningHistory(userId: userId, limit: 50)
                print("[Debug] ProfileViewModel: Successfully fetched \(listeningHistory.count) listening history items.")
                for item in listeningHistory {
                    print("[Debug] ProfileViewModel: Fetched item: \(item.song?.title ?? "N/A") played at \(item.timestamp)")
                }
            } else {
                print("[Debug] ProfileViewModel: No user ID found. Setting listening history to empty.")
                listeningHistory = []
            }
        } catch {
            print("[Debug] ProfileViewModel: Failed to fetch listening history: \(error)")
            listeningHistory = []
        }
    }
    
    func fetchData() async {
        print("Debug: fetchData started.")
        isLoading = true
        error = nil
        
        do {
            // Fetch user profile
            try await fetchUserProfile()
            print("Debug: fetchUserProfile completed. User is \(user?.display_name ?? "nil")")
            
            // Fetch listening history
            await fetchListeningHistory()
            
            // Fetch favorites
            await fetchFavorites()
            
            // Fetch platform connections
            await fetchPlatformConnections()
            
            // Fetch follower info
            await fetchFollowerInfo()
            
        } catch {
            self.error = error
        }
        
        isLoading = false
        print("Debug: fetchData finished.")
    }
    
    func fetchFollowerInfo() async {
        guard let userId = user?.id else {
            print("Debug: fetchFollowerInfo returned because user.id is nil.")
            return
        }
        print("Debug: fetchFollowerInfo for userId: \(userId)")
        
        do {
            guard let userUUID = UUID(uuidString: userId) else {
                print("Debug: fetchFollowerInfo returned because userId is not a valid UUID.")
                return
            }
            let followers = try await profileService.getFollowers(userId: userUUID)
            let following = try await profileService.getFollowing(userId: userUUID)
            
            await MainActor.run {
                print("Debug: Fetched \(followers.count) followers and \(following.count) following.")
                self.followers = followers
                self.following = following
                self.followerCount = followers.count
                self.followingCount = following.count
            }
        } catch {
            // For now, fail silently
            print("Error fetching follower info: \(error.localizedDescription)")
        }
    }
    
    func addFavoriteSong(_ song: Song) async {
        do {
            try await musicService.addFavoriteSong(song)
            await fetchFavorites()
        } catch {
            self.error = error
        }
    }
    
    func addFavoriteAlbum(_ album: Album) async {
        do {
            try await musicService.addFavoriteAlbum(album)
            await fetchFavorites()
        } catch {
            self.error = error
        }
    }
    
    func addFavoriteArtist(_ artist: String) async {
        do {
            // Save artist to backend (implement this in SupabaseService)
            try await musicService.addFavoriteArtist(artist)
            await fetchFavorites()
        } catch {
            self.error = error
        }
    }
    
    func removeFavoriteSong(_ song: Song) async {
        do {
            try await musicService.removeFavoriteSong(song)
            await fetchFavorites()
        } catch {
            self.error = error
            print("Error removing favorite song: \(error)")
        }
    }
    
    func removeFavoriteAlbum(_ album: Album) async {
        do {
            try await musicService.removeFavoriteAlbum(album)
            await fetchFavorites()
        } catch {
            self.error = error
            print("Error removing favorite album: \(error)")
        }
    }
    
    func removeFavoriteArtist(_ artist: String) async {
        do {
            try await musicService.removeFavoriteArtist(artist)
            await fetchFavorites()
        } catch {
            self.error = error
            print("Error removing favorite artist: \(error)")
        }
    }
    
    // Save profile with image, bio, and website links
    func saveProfile(profileImage: UIImage?, bio: String, websiteLinks: [String], authViewModel: AuthViewModel) async {
        isLoading = true
        defer { isLoading = false }
        do {
            var avatarUrl: String? = nil
            if let image = profileImage {
                avatarUrl = try await profileService.uploadProfileImage(image)
            }
            // Update the user profile, including website links if supported
            try await ProfileService.shared.updateUserProfileWithLinks(
                bio: bio,
                avatarUrl: avatarUrl,
                websiteLinks: websiteLinks
            )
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
                id: UUID().uuidString,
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
    
    // MARK: - Review Operations
    
    func updateSongReview(_ song: Song, review: String) async {
        do {
            try await ReviewService.shared.updateSongReview(song, review: review)
        } catch {
            self.error = error
        }
    }
    
    func updateAlbumReview(_ album: Album, review: String) async {
        do {
            try await ReviewService.shared.updateAlbumReview(album, review: review)
        } catch {
            self.error = error
        }
    }
    
    func updateArtistReview(_ artist: String, review: String) async {
        do {
            try await ReviewService.shared.updateArtistReview(artist, review: review)
        } catch {
            self.error = error
        }
    }
    
    func getSongReview(_ song: Song) async -> String? {
        do {
            return try await ReviewService.shared.getSongReview(song)
        } catch {
            self.error = error
            return nil
        }
    }
    
    func getAlbumReview(_ album: Album) async -> String? {
        do {
            return try await ReviewService.shared.getAlbumReview(album)
        } catch {
            self.error = error
            return nil
        }
    }
    
    func getArtistReview(_ artist: String) async -> String? {
        do {
            return try await ReviewService.shared.getArtistReview(artist)
        } catch {
            self.error = error
            return nil
        }
    }
    
    func updateSongRating(_ song: Song, rating: Int) async {
        do {
            try await ReviewService.shared.updateSongRating(song, rating: rating)
        } catch {
            self.error = error
        }
    }
    
    func updateAlbumRating(_ album: Album, rating: Int) async {
        do {
            try await ReviewService.shared.updateAlbumRating(album, rating: rating)
        } catch {
            self.error = error
        }
    }
    
    func updateArtistRating(_ artist: String, rating: Int) async {
        do {
            try await ReviewService.shared.updateArtistRating(artist, rating: rating)
        } catch {
            self.error = error
        }
    }
    
    func getSongRating(_ song: Song) async -> Int? {
        do {
            return try await ReviewService.shared.getSongRating(song)
        } catch {
            self.error = error
            return nil
        }
    }
    
    func getAlbumRating(_ album: Album) async -> Int? {
        do {
            return try await ReviewService.shared.getAlbumRating(album)
        } catch {
            self.error = error
            return nil
        }
    }
    
    func getArtistRating(_ artist: String) async -> Int? {
        do {
            return try await ReviewService.shared.getArtistRating(artist)
        } catch {
            self.error = error
            return nil
        }
    }
} 
