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
        
        
        // Post notification that review posting has started
        let reviewId = UUID().uuidString
        await MainActor.run {
            NotificationCenter.default.post(name: .reviewPostingStarted, object: reviewId)
        }
        
        isLoading = true
        defer { 
            isLoading = false 
        }
        
        do {
            switch item {
            case let song as Song:
                try await updateSongReviewAndRating(song, review: review, rating: rating)
            case let album as Album:
                try await updateAlbumReviewAndRating(album, review: review, rating: rating)
            case let artist as String:
                try await updateArtistReviewAndRating(artist, review: review, rating: rating)
            default:
                throw ReviewError.unsupportedType
            }
            
            self.error = nil

            // Post success notification immediately - we'll fetch the full review in the background
            await MainActor.run {
                NotificationCenter.default.post(name: .reviewCreated, object: nil)
            }
            
            // Fetch the newly updated/created review in background and post detailed notification
            Task.detached(priority: .background) {
                do {
                    // Wait a moment for database consistency
                    try await Task.sleep(nanoseconds: 1_000_000_000) // 1 second for better consistency
                    
                    let currentUserId = try await client.auth.session.user.id.uuidString
                    let latestReview: UserFavorite?
                    switch item {
                    case let song as Song:
                        latestReview = try await self.fetchReviewsForSong(song, limit: 10).first { $0.userId.lowercased() == currentUserId.lowercased() }
                    case let album as Album:
                        latestReview = try await self.fetchReviewsForAlbum(album, limit: 10).first { $0.userId.lowercased() == currentUserId.lowercased() }
                    case let artist as String:
                        latestReview = try await self.fetchReviewsForArtist(artist, limit: 10).first { $0.userId.lowercased() == currentUserId.lowercased() }
                    default:
                        latestReview = nil
                    }
                    if let fav = latestReview {
                        await MainActor.run {
                            NotificationCenter.default.post(name: .reviewUpdated, object: fav)
                        }
                    } else {
                        // Post a fallback notification to ensure UI state is cleared
                        await MainActor.run {
                            NotificationCenter.default.post(name: .reviewPostingFailed, object: nil)
                        }
                    }
                } catch {
                    // Post failure notification to ensure UI state is cleared
                    await MainActor.run {
                        NotificationCenter.default.post(name: .reviewPostingFailed, object: error)
                    }
                }
            }
            
        } catch {
            let errorMessage = "Failed to update review: \(error.localizedDescription)"
            self.error = errorMessage
            
            // Post notification that review posting failed
            await MainActor.run {
                NotificationCenter.default.post(name: .reviewPostingFailed, object: error)
            }
            
            throw error
        }
    }

    /// Update an album review with optional attached song IDs (preserves order).
    /// - Parameters:
    ///   - album: Album being reviewed
    ///   - review: Optional text
    ///   - rating: Optional rating
    ///   - attachedSongIds: Array of canonical song UUIDs to attach under the review
    func updateReview(for album: Album, review: String?, rating: Double?, attachedSongIds: [UUID]) async throws {
        try await updateAlbumReviewAndRating(album, review: review, rating: rating, attachedSongIds: attachedSongIds)
    }

    /// Update an album review ensuring each attached song exists; stores canonical IDs in metadata
    func updateReview(for album: Album, review: String?, rating: Double?, attachedSongs: [Song]) async throws {
        // Ensure songs exist and collect canonical UUIDs in the selected order
        var ids: [UUID] = []
        for song in attachedSongs {
            let cid = try await ensureSongExists(song)
            ids.append(cid)
        }
        try await updateAlbumReviewAndRating(album, review: review, rating: rating, attachedSongIds: ids)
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

    /// Load attached song IDs for the current user's album review from metadata
    func getAttachedSongIds(for album: Album) async -> [UUID] {
        guard let client = client else { return [] }
        do {
            let userId = try await client.auth.session.user.id
            let rows: [UserFavorite] = try await client.database
                .from("reviews")
                .select("item_metadata")
                .eq("user_id", value: userId.uuidString)
                .eq("item_type", value: "album")
                .eq("item_id", value: album.id.uuidString)
                .limit(1)
                .execute()
                .value
            guard let meta = rows.first?.itemMetadata,
                  let data = meta.data(using: .utf8),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let idStrings = json["attachedSongIds"] as? [String] else {
                return []
            }
            return idStrings.compactMap { UUID(uuidString: $0) }
        } catch {
            return []
        }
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
            return existingSong.id
        }
        
        // Song doesn't exist, so we need to create it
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
    
    func fetchReviewsForAlbumByTitle(_ album: Album, limit: Int = 20) async throws -> [UserFavorite] {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        print("🔍 Searching for album reviews by title: '\(album.title)' and artist: '\(album.artist)'")
        
        // Search for reviews by album title and artist instead of ID
        let reviews: [UserFavorite] = try await client.from("reviews")
            .select("*, user:profiles(*)")
            .eq("item_type", value: "album")
            .eq("title", value: album.title)
            .eq("artist", value: album.artist)
            .order("created_at", ascending: false)
            .limit(limit)
            .execute()
            .value
        
        print("🔍 Found \(reviews.count) raw reviews before filtering")
        
        // Filter out reviews from users who have blocked the current user
        let filteredReviews = await filterUsersWhoBlockedMe(from: reviews)
        
        print("🔍 Found \(filteredReviews.count) reviews after filtering blocked users")
        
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
        
        let userId = try await client.auth.session.user.id
        
        // Ensure the song exists in the songs table first
        let canonicalSongId = try await ensureSongExists(song)
        
        // Use the song's existing artwork URL directly (from listening history imports)
        // This preserves the correct artwork from Apple Music/Spotify APIs
        var albumArtUrl = song.albumArtUrl
        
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
        
        try await client.database
            .from("reviews")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    // MARK: - Artwork Finding Helper
    private enum SearchType {
        case song, album
    }
    
    private func searchArtwork(searchTerm: String, searchType: SearchType) async -> String? {
        let entity = searchType == .song ? "song" : "album"
        let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: entity)
        return artworkUrl.isEmpty ? nil : artworkUrl
    }
    
    private func findArtworkForSong(_ song: Song) async -> String {
        // If song already has artwork, return it
        if !song.albumArtUrl.isEmpty {
            return song.albumArtUrl
        }
        
        // Try to find artwork using different strategies
        let searchTerm = song.album.isEmpty ? song.title : song.album
        
        // Strategy 1: Search by album name
        if let artworkUrl = await searchArtwork(searchTerm: searchTerm, searchType: .album) {
            return artworkUrl
        }
        
        // Strategy 2: Search by song title
        if let artworkUrl = await searchArtwork(searchTerm: song.title, searchType: .song) {
            return artworkUrl
        }
        
        // Strategy 3: Search by song title with artist
        if let artworkUrl = await searchArtwork(searchTerm: "\(song.title) \(song.artist)", searchType: .song) {
            return artworkUrl
        }
        
        // Strategy 4: Search by album with artist
        if let artworkUrl = await searchArtwork(searchTerm: "\(song.album) \(song.artist)", searchType: .album) {
            return artworkUrl
        }
        
        return ""
    }
    
    private func findArtworkForAlbum(_ album: Album) async -> String {
        // If album already has artwork, return it
        if !album.artworkUrl.isEmpty {
            return album.artworkUrl
        }
        
        // Try to find artwork using different strategies
        let searchTerm = album.title
        
        // Strategy 1: Search by album name
        if let artworkUrl = await searchArtwork(searchTerm: searchTerm, searchType: .album) {
            return artworkUrl
        }
        
        // Strategy 2: Search by album with artist
        if let artworkUrl = await searchArtwork(searchTerm: "\(album.title) \(album.artist)", searchType: .album) {
            return artworkUrl
        }
        
        // Strategy 3: Search by artist
        if let artworkUrl = await searchArtwork(searchTerm: album.artist, searchType: .album) {
            return artworkUrl
        }
        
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
    private func updateAlbumReviewAndRating(_ album: Album, review: String?, rating: Double?, attachedSongIds: [UUID]? = nil) async throws {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        let albumId = album.id.uuidString
        
        // Try to find artwork if the album doesn't have it
        var artworkUrl = album.artworkUrl
        if artworkUrl.isEmpty {
            artworkUrl = await findArtworkForAlbum(album)
        }
        
        var metadata: [String: Any] = [
            "title": album.title,
            "artist": album.artist,
            "artworkUrl": artworkUrl,
            "spotifyId": album.spotifyId ?? "",
            "appleMusicId": album.appleMusicId ?? ""
        ]

        // Store attachments in metadata to avoid schema changes
        if let attachedSongIds = attachedSongIds {
            // If provided (even empty), set explicitly to reflect intent; otherwise preserve
            metadata["attachedSongIds"] = attachedSongIds.map { $0.uuidString }
        }
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Reuse existing review ID if present to avoid breaking relations
        struct ReviewIdRow: Decodable { let id: String }
        let existingReviews: [ReviewIdRow] = try await client.database
            .from("reviews")
            .select("id,user_id")
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "album")
            .eq("item_id", value: albumId)
            .limit(1)
            .execute()
            .value

        let reviewIdToUse = existingReviews.first?.id ?? UUID().uuidString

        let favorite = UserFavoriteInsert(
            id: reviewIdToUse,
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
