import Foundation
import Supabase
import SwiftUI

@MainActor
class UnifiedReviewService: ObservableObject {
    static let shared = UnifiedReviewService()
    
    @Published var error: String?
    @Published var isLoading = false
    @Published var initializationError: String?
    
    private let client: SupabaseClient?
    private let supabaseUrl: String
    private let supabaseKey: String
    
    // Helper struct for review ID queries
    private struct ReviewIdOnly: Decodable { let id: String }
    
    private init() {
        // Store configuration values
        supabaseUrl = AppConfig.shared.supabaseUrl
        supabaseKey = AppConfig.shared.supabaseAnonKey
        
        // Check if configuration is valid
        guard AppConfig.shared.isConfigurationValid else {
            self.client = nil
            self.initializationError = AppConfig.shared.configurationError
            return
        }
        
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            self.client = nil
            self.initializationError = "Invalid Supabase URL in configuration"
            return
        }
        
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
        self.initializationError = nil
    }
    
    // MARK: - Unified Review Operations
    
    func updateReview<T>(for item: T, review: String?, rating: Double?) async throws {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        print("🔄 [UnifiedReviewService] Starting updateReview")
        print("📊 [UnifiedReviewService] Parameters - review: \(review?.prefix(50) ?? "nil"), rating: \(rating ?? 0)")
        
        // Post notification that review posting has started
        let reviewId = UUID().uuidString
        await MainActor.run {
            NotificationCenter.default.post(name: .reviewPostingStarted, object: reviewId)
        }
        
        isLoading = true
        defer { 
            isLoading = false 
            print("✅ [UnifiedReviewService] Finished updateReview, isLoading set to false")
        }
        
        do {
            switch item {
            case let song as Song:
                print("🎵 [UnifiedReviewService] Updating song review for: \(song.title)")
                try await updateSongReviewAndRating(song, review: review, rating: rating)
            case let album as Album:
                print("💿 [UnifiedReviewService] Updating album review for: \(album.title)")
                try await updateAlbumReviewAndRating(album, review: review, rating: rating)
            case let artist as String:
                print("🎤 [UnifiedReviewService] Updating artist review for: \(artist)")
                try await updateArtistReviewAndRating(artist, review: review, rating: rating)
            default:
                print("❌ [UnifiedReviewService] ERROR: Unsupported type")
                throw ReviewError.unsupportedType
            }
            
            print("✅ [UnifiedReviewService] Review updated successfully")
            self.error = nil

            // Post success notification immediately - we'll fetch the full review in the background
            print("✅ [UnifiedReviewService] Review saved successfully, posting notification")
            await MainActor.run {
                NotificationCenter.default.post(name: .reviewCreated, object: nil)
            }
            
            // Fetch the newly updated/created review in background and post detailed notification
            Task.detached(priority: .background) {
                do {
                    // Wait a moment for database consistency
                    try await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                    
                    let currentUserId = try await client.auth.session.user.id.uuidString
                    let latestReview: UserFavorite?
                    switch item {
                    case let song as Song:
                        latestReview = try await self.fetchReviewsForSong(song, limit: 10).first { $0.userId == currentUserId }
                    case let album as Album:
                        latestReview = try await self.fetchReviewsForAlbum(album, limit: 10).first { $0.userId == currentUserId }
                    case let artist as String:
                        latestReview = try await self.fetchReviewsForArtist(artist, limit: 10).first { $0.userId == currentUserId }
                    default:
                        latestReview = nil
                    }
                    if let fav = latestReview {
                        await MainActor.run {
                            NotificationCenter.default.post(name: .reviewUpdated, object: fav)
                        }
                        print("✅ [UnifiedReviewService] Posted detailed review notification with data")
                    } else {
                        print("⚠️ [UnifiedReviewService] Could not find newly created review")
                    }
                } catch {
                    print("⚠️ [UnifiedReviewService] Could not fetch newly created review for detailed notification: \(error)")
                }
            }
            
        } catch {
            let errorMessage = "Failed to update review: \(error.localizedDescription)"
            print("❌ [UnifiedReviewService] ERROR: \(errorMessage)")
            print("🔍 [UnifiedReviewService] Full error: \(error)")
            self.error = errorMessage
            
            // Post notification that review posting failed
            await MainActor.run {
                NotificationCenter.default.post(name: .reviewPostingFailed, object: error)
            }
            
            throw error
        }
    }
    
    func getReview<T>(for item: T) async -> String? {
        guard let client = client else {
            return nil
        }
        do {
            switch item {
            case let song as Song:
                return try await getSongReview(song)
            case let album as Album:
                return try await getAlbumReview(album)
            case let artist as String:
                return try await getArtistReview(artist)
            default:
                return nil
            }
        } catch {
            self.error = "Failed to load review: \(error.localizedDescription)"
            return nil
        }
    }
    
    func getRating<T>(for item: T) async -> Double? {
        guard let client = client else {
            return nil
        }
        do {
            switch item {
            case let song as Song:
                return try await getSongRating(song)
            case let album as Album:
                return try await getAlbumRating(album)
            case let artist as String:
                return try await getArtistRating(artist)
            default:
                return nil
            }
        } catch {
            self.error = "Failed to load rating: \(error.localizedDescription)"
            return nil
        }
    }
    
    func loadReviewData<T>(for item: T) async -> (review: String, rating: Double) {
        guard let client = client else {
            return (review: "", rating: 0.0)
        }
        async let reviewTask = getReview(for: item)
        async let ratingTask = getRating(for: item)
        
        let review = await reviewTask ?? ""
        let rating = await ratingTask ?? 0.0
        
        return (review: review, rating: rating)
    }
    
    func deleteReview<T>(for item: T) async throws {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        isLoading = true
        defer { isLoading = false }
        
        do {
            let reviewId: String
            switch item {
            case let song as Song:
                let canonicalId = try await MusicService.shared.getCanonicalSongId(for: song)
                // Use a minimal struct instead of full UserFavorite
                let reviews: [ReviewIdOnly] = try await client.from("reviews").select("id").eq("item_id", value: canonicalId.uuidString).execute().value
                reviewId = reviews.first?.id ?? ""
                try await deleteSongReview(song)
            case let album as Album:
                reviewId = album.id.uuidString
                try await deleteAlbumReview(album)
            case let artist as String:
                // Use a minimal struct instead of full UserFavorite
                let reviews: [ReviewIdOnly] = try await client.from("reviews").select("id").eq("title", value: artist).execute().value
                reviewId = reviews.first?.id ?? ""
                try await deleteArtistReview(artist)
            default:
                throw ReviewError.unsupportedType
            }
            
            if !reviewId.isEmpty {
                // Notifications are now automatically handled by database triggers and foreign key constraints
                // The new notification system uses content_id to link notifications to reviews
                // When a review is deleted, related notifications will be cleaned up automatically
            }
            
            self.error = nil
            
        } catch {
            let errorMessage = "Failed to delete review: \(error.localizedDescription)"
            self.error = errorMessage
            throw error
        }
    }
    
    // MARK: - Helper Functions
    
    /// Ensures a song exists in the songs table and returns its canonical ID
    private func ensureSongExists(_ song: Song) async throws -> UUID {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        // First try to get the canonical song ID (this will find existing songs)
        let canonicalSongId = try await MusicService.shared.getCanonicalSongId(for: song)
        
        // Check if the song actually exists in the songs table
        let existingSongs: [Song] = try await client.database
            .from("songs")
            .select()
            .eq("id", value: canonicalSongId.uuidString)
            .limit(1)
            .execute()
            .value
        
        if let existingSong = existingSongs.first {
            print("🎵 [UnifiedReviewService] Song already exists in songs table: \(existingSong.title)")
            return existingSong.id
        }
        
        // Song doesn't exist, so we need to create it
        print("🆕 [UnifiedReviewService] Creating new song in songs table: \(song.title)")
        
        let songInsert = Song(
            id: canonicalSongId,
            title: song.title,
            artist: song.artist,
            album: song.album,
            albumArtUrl: song.albumArtUrl,
            duration: song.duration,
            genre: song.genre,
            releaseDate: song.releaseDate,
            createdAt: Date(),
            spotifyId: song.spotifyId,
            appleMusicId: song.appleMusicId,
            previewUrl: song.previewUrl,
            externalUrls: song.externalUrls,
            playedAt: song.playedAt,
            isrc: song.isrc
        )
        
        try await client.database
            .from("songs")
            .upsert(songInsert, onConflict: "id")
            .execute()
        
        print("✅ [UnifiedReviewService] Successfully created song in songs table")
        return canonicalSongId
    }
    
    // MARK: - Fetch Community Reviews
    
    func fetchReviewsForSong(_ song: Song, limit: Int = 20) async throws -> [UserFavorite] {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let canonicalSongId = try await MusicService.shared.getCanonicalSongId(for: song)
        let reviews: [UserFavorite] = try await client.from("reviews")
            .select("*, user:profiles(*)")
            .eq("item_type", value: "song")
            .eq("item_id", value: canonicalSongId.uuidString)
            .order("created_at", ascending: false)
            .limit(limit)
            .execute()
            .value
        
        // Filter out reviews from users who have blocked the current user
        let filteredReviews = await filterUsersWhoBlockedMe(from: reviews)
        
        return filteredReviews
    }
    
    func fetchReviewsForAlbum(_ album: Album, limit: Int = 20) async throws -> [UserFavorite] {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let albumId = album.id.uuidString
        let reviews: [UserFavorite] = try await client.from("reviews")
            .select("*, user:profiles(*)")
            .eq("item_type", value: "album")
            .eq("item_id", value: albumId)
            .order("created_at", ascending: false)
            .limit(limit)
            .execute()
            .value
        
        // Filter out reviews from users who have blocked the current user
        let filteredReviews = await filterUsersWhoBlockedMe(from: reviews)
        
        return filteredReviews
    }
    
    func fetchReviewsForArtist(_ artist: String, limit: Int = 20) async throws -> [UserFavorite] {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let reviews: [UserFavorite] = try await client.from("reviews")
            .select("*, user:profiles(*)")
            .eq("item_type", value: "artist")
            .eq("item_id", value: artist)
            .order("created_at", ascending: false)
            .limit(limit)
            .execute()
            .value
        
        // Filter out reviews from users who have blocked the current user
        let filteredReviews = await filterUsersWhoBlockedMe(from: reviews)
        
        return filteredReviews
    }
    
    func fetchAllReviews(limit: Int = 50, offset: Int = 0) async throws -> [UserFavorite] {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        return try await client.from("reviews")
            .select("*, user:profiles(*)")
            .or("review.not.is.null,rating.not.is.null")
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
    }
    
    // Fetch discovery shares for homepage feed
    func fetchDiscoveryShares(limit: Int = 50, offset: Int = 0) async throws -> [UserFavorite] {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        return try await client.from("reviews")
            .select("*, user:profiles(*)")
            .contains("item_metadata", value: ["share_type": "discovery"])
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
    }
    
    func fetchUserReviews(userId: String, limit: Int = 50, offset: Int = 0, currentUserId: UUID? = nil) async throws -> [UserFavorite] {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let reviews: [UserFavorite] = try await client.from("reviews")
            .select("*, user:profiles(*)")
            .eq("user_id", value: userId)
            .or("review.not.is.null,rating.not.is.null")
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
        
        // Filter out reviews from blocked users if currentUserId is provided
        if let currentUserId = currentUserId {
            return await filterBlockedUsers(from: reviews, currentUserId: currentUserId)
        }
        
        return reviews
    }
    
    // MARK: - Block Filtering
    
    /// Filter out reviews from users that the current user has blocked
    private func filterBlockedUsers(from reviews: [UserFavorite], currentUserId: UUID) async -> [UserFavorite] {
        var filteredReviews = reviews
        
        // Get all users that the current user has blocked
        do {
            let blockedProfiles = try await BlockService.shared.getBlockedUsers(for: currentUserId)
            let blockedUserIds = Set(blockedProfiles.compactMap { UUID(uuidString: $0.id) })
            
            // Filter out reviews from blocked users
            filteredReviews = reviews.filter { review in
                guard let reviewUserId = UUID(uuidString: review.userId) else { return true }
                return !blockedUserIds.contains(reviewUserId)
            }
        } catch {
            print("[UnifiedReviewService] Error filtering blocked users: \(error)")
            // If filtering fails, return original reviews
            return reviews
        }
        
        return filteredReviews
    }
    
    /// Filter out reviews from users who have blocked the current user
    private func filterUsersWhoBlockedMe(from reviews: [UserFavorite]) async -> [UserFavorite] {
        var filteredReviews = reviews
        
        // Get current user ID
        guard let client = client else { return reviews }
        
        do {
            let currentUserId = try await client.auth.user().id
            let usersWhoBlockedMe = try await BlockService.shared.getUsersWhoBlockedMe(userId: currentUserId)
            let usersWhoBlockedMeSet = Set(usersWhoBlockedMe)
            
            // Filter out reviews from users who have blocked the current user
            filteredReviews = reviews.filter { review in
                guard let reviewUserId = UUID(uuidString: review.userId) else { return true }
                return !usersWhoBlockedMeSet.contains(reviewUserId)
            }
        } catch {
            print("[UnifiedReviewService] Error filtering users who blocked me: \(error)")
            // If filtering fails, return original reviews
            return reviews
        }
        
        return filteredReviews
    }
    
    // Fetch user reviews excluding discovery shares (for profile pages)
    func fetchUserReviewsExcludingDiscoveries(userId: String, limit: Int = 50, offset: Int = 0) async throws -> [UserFavorite] {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        return try await client.from("reviews")
            .select("*, user:profiles(*)")
            .eq("user_id", value: userId)
            // Include reviews where share_type is either NULL or not equal to "discovery"
            .or("item_metadata->>share_type.is.null,item_metadata->>share_type.neq.discovery")
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
    }
    
    func fetchReviewById(_ reviewId: UUID) async throws -> UserFavorite? {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let reviews: [UserFavorite] = try await client.from("reviews")
            .select("*, user:profiles(*)")
            .eq("id", value: reviewId.uuidString)
            .limit(1)
            .execute()
            .value
        
        return reviews.first
    }
    
    func clearError() {
        error = nil
    }
    
    // MARK: - Private Implementation Methods
    
    // Song Operations
    private func updateSongReviewAndRating(_ song: Song, review: String?, rating: Double?) async throws {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        print("🔄 [UnifiedReviewService] Starting updateSongReviewAndRating")
        print("📊 [UnifiedReviewService] Song: \(song.title), review: \(review?.prefix(50) ?? "nil"), rating: \(rating ?? 0)")
        
        let userId = try await client.auth.session.user.id
        print("👤 [UnifiedReviewService] User ID: \(userId)")
        
        // Ensure the song exists in the songs table first
        let canonicalSongId = try await ensureSongExists(song)
        print("🎵 [UnifiedReviewService] Canonical song ID: \(canonicalSongId)")
        
        // Try to find artwork if the song doesn't have it
        var albumArtUrl = song.albumArtUrl
        if albumArtUrl.isEmpty {
            print("🔍 [UnifiedReviewService] Song has no artwork URL, attempting to find artwork...")
            albumArtUrl = await findArtworkForSong(song)
            if !albumArtUrl.isEmpty {
                print("✅ [UnifiedReviewService] Found artwork URL: \(albumArtUrl)")
            } else {
                print("❌ [UnifiedReviewService] Could not find artwork for song")
            }
        }
        
        let metadata: [String: Any] = [
            "title": song.title,
            "artist": song.artist,
            "album": song.album,
            "albumArtUrl": albumArtUrl,
            "spotifyId": song.spotifyId ?? "",
            "appleMusicId": song.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Reuse existing review ID if it exists to avoid breaking FK relations (likes, comments)
        struct ReviewIdRow: Decodable { let id: String }
        let existingReviews: [ReviewIdRow] = try await client.database
            .from("reviews")
            .select("id,user_id")
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "song")
            .eq("item_id", value: canonicalSongId.uuidString)
            .limit(1)
            .execute()
            .value

        let reviewIdToUse = existingReviews.first?.id ?? UUID().uuidString

        let favorite = UserFavoriteInsert(
            id: reviewIdToUse,
            user_id: userId.uuidString,
            item_type: "song",
            item_id: canonicalSongId.uuidString,
            song_id: canonicalSongId.uuidString,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            title: song.title,
            artist: song.artist,
            album: song.album,
            review: review,
            rating: rating
        )
        
        print("📝 [UnifiedReviewService] Created UserFavoriteInsert with rating: \(favorite.rating ?? 0)")
        print("🔄 [UnifiedReviewService] Attempting database upsert...")
        
        try await client.database
            .from("reviews")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
            
        print("✅ [UnifiedReviewService] Database upsert completed successfully")
    }
    
    // MARK: - Artwork Finding Helper
    private func findArtworkForSong(_ song: Song) async -> String {
        print("🔍 [UnifiedReviewService] Finding artwork for: \(song.title) by \(song.artist)")
        
        // Strategy 1: Try with artist + album
        if !song.artist.isEmpty && !song.album.isEmpty {
            let searchTerm = "\(song.artist) \(song.album)"
            print("🔍 [UnifiedReviewService] Strategy 1: Searching for '\(searchTerm)' (album)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty {
                print("✅ [UnifiedReviewService] Found artwork with artist + album: \(artworkUrl)")
                return artworkUrl
            }
        }
        
        // Strategy 2: Try with artist + song title
        if !song.artist.isEmpty && !song.title.isEmpty {
            let searchTerm = "\(song.artist) \(song.title)"
            print("🔍 [UnifiedReviewService] Strategy 2: Searching for '\(searchTerm)' (song)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "song")
            if !artworkUrl.isEmpty {
                print("✅ [UnifiedReviewService] Found artwork with artist + title: \(artworkUrl)")
                return artworkUrl
            }
        }
        
        // Strategy 3: Try with just song title
        if !song.title.isEmpty {
            let searchTerm = song.title
            print("🔍 [UnifiedReviewService] Strategy 3: Searching for '\(searchTerm)' (song)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "song")
            if !artworkUrl.isEmpty {
                print("✅ [UnifiedReviewService] Found artwork with title only: \(artworkUrl)")
                return artworkUrl
            }
        }
        
        // Strategy 4: Try with just artist name
        if !song.artist.isEmpty {
            let searchTerm = song.artist
            print("🔍 [UnifiedReviewService] Strategy 4: Searching for '\(searchTerm)' (album)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty {
                print("✅ [UnifiedReviewService] Found artwork with artist only: \(artworkUrl)")
                return artworkUrl
            }
        }
        
        print("❌ [UnifiedReviewService] All artwork search strategies failed")
        return ""
    }
    
    private func findArtworkForAlbum(_ album: Album) async -> String {
        print("🔍 [UnifiedReviewService] Finding artwork for album: \(album.title) by \(album.artist)")
        
        // Strategy 1: Try with artist + album
        if !album.artist.isEmpty && !album.title.isEmpty {
            let searchTerm = "\(album.artist) \(album.title)"
            print("🔍 [UnifiedReviewService] Strategy 1: Searching for '\(searchTerm)' (album)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty {
                print("✅ [UnifiedReviewService] Found artwork with artist + album: \(artworkUrl)")
                return artworkUrl
            }
        }
        
        // Strategy 2: Try with just album title
        if !album.title.isEmpty {
            let searchTerm = album.title
            print("🔍 [UnifiedReviewService] Strategy 2: Searching for '\(searchTerm)' (album)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty {
                print("✅ [UnifiedReviewService] Found artwork with album title only: \(artworkUrl)")
                return artworkUrl
            }
        }
        
        // Strategy 3: Try with just artist name
        if !album.artist.isEmpty {
            let searchTerm = album.artist
            print("🔍 [UnifiedReviewService] Strategy 3: Searching for '\(searchTerm)' (album)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty {
                print("✅ [UnifiedReviewService] Found artwork with artist only: \(artworkUrl)")
                return artworkUrl
            }
        }
        
        print("❌ [UnifiedReviewService] All album artwork search strategies failed")
        return ""
    }
    
    private func getSongReview(_ song: Song) async throws -> String? {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        let canonicalSongId = try await MusicService.shared.getCanonicalSongId(for: song)
        let favorites: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "song")
            .eq("item_id", value: canonicalSongId.uuidString)
            .execute()
            .value
        
        return favorites.first?.review
    }
    
    private func getSongRating(_ song: Song) async throws -> Double? {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        let canonicalSongId = try await MusicService.shared.getCanonicalSongId(for: song)
        let favorites: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "song")
            .eq("item_id", value: canonicalSongId.uuidString)
            .execute()
            .value
        
        return favorites.first?.rating
    }
    
    private func deleteSongReview(_ song: Song) async throws {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        let canonicalSongId = try await MusicService.shared.getCanonicalSongId(for: song)
        try await client.database
            .from("reviews")
            .delete()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "song")
            .eq("item_id", value: canonicalSongId.uuidString)
            .execute()
    }
    
    // Album Operations
    private func updateAlbumReviewAndRating(_ album: Album, review: String?, rating: Double?) async throws {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        let albumId = album.id.uuidString
        
        // Try to find artwork if the album doesn't have it
        var artworkUrl = album.artworkUrl
        if artworkUrl.isEmpty {
            print("🔍 [UnifiedReviewService] Album has no artwork URL, attempting to find artwork...")
            artworkUrl = await findArtworkForAlbum(album)
            if !artworkUrl.isEmpty {
                print("✅ [UnifiedReviewService] Found artwork URL: \(artworkUrl)")
            } else {
                print("❌ [UnifiedReviewService] Could not find artwork for album")
            }
        }
        
        let metadata: [String: Any] = [
            "title": album.title,
            "artist": album.artist,
            "artworkUrl": artworkUrl,
            "spotifyId": album.spotifyId ?? "",
            "appleMusicId": album.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "album",
            item_id: albumId,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            title: album.title,
            artist: album.artist,
            album: album.title,
            review: review,
            rating: rating
        )
        
        try await client.database
            .from("reviews")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    private func getAlbumReview(_ album: Album) async throws -> String? {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        let albumId = album.id.uuidString
        
        let favorites: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "album")
            .eq("item_id", value: albumId)
            .execute()
            .value
        
        return favorites.first?.review
    }
    
    private func getAlbumRating(_ album: Album) async throws -> Double? {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        let albumId = album.id.uuidString
        
        let favorites: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "album")
            .eq("item_id", value: albumId)
            .execute()
            .value
        
        return favorites.first?.rating
    }
    
    private func deleteAlbumReview(_ album: Album) async throws {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        try await client.database
            .from("reviews")
            .delete()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "album")
            .eq("item_id", value: album.id.uuidString)
            .execute()
    }
    
    // Artist Operations
    private func updateArtistReviewAndRating(_ artist: String, review: String?, rating: Double?) async throws {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "artist",
            item_id: artist,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: nil as String?,
            title: artist,
            artist: artist,
            album: nil,
            review: review,
            rating: rating
        )
        
        try await client.database
            .from("reviews")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    private func getArtistReview(_ artist: String) async throws -> String? {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        let favorites: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "artist")
            .eq("item_id", value: artist)
            .execute()
            .value
        
        return favorites.first?.review
    }
    
    private func getArtistRating(_ artist: String) async throws -> Double? {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        let favorites: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "artist")
            .eq("item_id", value: artist)
            .execute()
            .value
        
        return favorites.first?.rating
    }
    
    private func deleteArtistReview(_ artist: String) async throws {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        try await client.database
            .from("reviews")
            .delete()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "artist")
            .eq("item_id", value: artist)
            .execute()
    }
}

// MARK: - Supporting Data Structures

public struct UserFavoriteInsert: Encodable {
    let id: String
    let user_id: String
    let item_type: String
    let item_id: String
    var song_id: String? = nil
    let display_order: Int
    let created_at: String
    let item_metadata: String?
    let title: String?
    let artist: String?
    let album: String?
    let review: String?
    let rating: Double?
}

enum ReviewError: LocalizedError {
    case unsupportedType
    
    var errorDescription: String? {
        switch self {
        case .unsupportedType:
            return "Unsupported item type for review"
        }
    }
} 