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
    
    func updateReview<T>(for item: T, review: String?, rating: Double?, reviewTitle: String? = nil) async throws {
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
            // Normalize rating to 0.5 step within 0.5...5.0 if provided
            let normalizedRating: Double? = {
                guard let r = rating else { return nil }
                let stepped = (r * 2).rounded() / 2
                let clamped = max(0.5, min(5.0, stepped))
                return clamped
            }()
            switch item {
            case let song as Song:
                try await updateSongReviewAndRating(song, review: review, rating: normalizedRating, reviewTitle: reviewTitle)
            case let album as Album:
                try await updateAlbumReviewAndRating(album, review: review, rating: normalizedRating, reviewTitle: reviewTitle)
            case let artist as String:
                try await updateArtistReviewAndRating(artist, review: review, rating: normalizedRating, reviewTitle: reviewTitle)
            default:
                throw ReviewError.unsupportedType
            }
            
            self.error = nil

            // Post success notification immediately - we'll fetch the full review in the background
            await MainActor.run {
                NotificationCenter.default.post(name: .reviewCreated, object: nil)
                // Analytics: review created event
                Analytics.shared.capture(.reviewCreated, properties: [
                    "item_type": (item is Song) ? "song" : (item is Album) ? "album" : (item is String) ? "artist" : "unknown",
                    "has_review_text": (review?.isEmpty == false),
                    "has_rating": (rating != nil)
                ])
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
    func updateReview(for album: Album, review: String?, rating: Double?, attachedSongIds: [UUID], reviewTitle: String? = nil) async throws {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        // Align behavior with generic updateReview: emit start, success, and background detailed update notifications
        let reviewId = UUID().uuidString
        await MainActor.run {
            NotificationCenter.default.post(name: .reviewPostingStarted, object: reviewId)
        }
        isLoading = true
        defer { isLoading = false }
        do {
            try await updateAlbumReviewAndRating(album, review: review, rating: rating, attachedSongIds: attachedSongIds, reviewTitle: reviewTitle)
            self.error = nil
            await MainActor.run {
                NotificationCenter.default.post(name: .reviewCreated, object: nil)
                Analytics.shared.capture(.reviewCreated, properties: [
                    "item_type": "album",
                    "has_review_text": (review?.isEmpty == false),
                    "has_rating": (rating != nil)
                ])
            }
            Task.detached(priority: .background) {
                do {
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                    let currentUserId = try await client.auth.session.user.id.uuidString
                    let latestReview = try await self.fetchReviewsForAlbum(album, limit: 10).first { $0.userId.lowercased() == currentUserId.lowercased() }
                    if let fav = latestReview {
                        await MainActor.run {
                            NotificationCenter.default.post(name: .reviewUpdated, object: fav)
                        }
                    } else {
                        await MainActor.run {
                            NotificationCenter.default.post(name: .reviewPostingFailed, object: nil)
                        }
                    }
                } catch {
                    await MainActor.run {
                        NotificationCenter.default.post(name: .reviewPostingFailed, object: error)
                    }
                }
            }
        } catch {
            let errorMessage = "Failed to update review: \(error.localizedDescription)"
            self.error = errorMessage
            await MainActor.run {
                NotificationCenter.default.post(name: .reviewPostingFailed, object: error)
            }
            throw error
        }
    }

    /// Update an album review ensuring each attached song exists; stores canonical IDs in metadata
    /// Resilient: if a particular song fails to resolve, it will be skipped so posting still succeeds.
    func updateReview(for album: Album, review: String?, rating: Double?, attachedSongs: [Song], reviewTitle: String? = nil) async throws {
        var ids: [UUID] = []
        for song in attachedSongs {
            do {
                let cid = try await ensureSongExists(song)
                ids.append(cid)
            } catch {
                #if DEBUG
                print("[UnifiedReviewService] Skipping failed song attachment (\(song.title)) error=\(error.localizedDescription)")
                #endif
                continue
            }
        }
        if ids.isEmpty {
            // No resolved attachments; preserve any existing attachments and still emit notifications via generic flow
            try await updateReview(for: album as Album, review: review, rating: rating, reviewTitle: reviewTitle)
        } else {
            try await updateReview(for: album, review: review, rating: rating, attachedSongIds: ids, reviewTitle: reviewTitle)
        }
    }

    /// Update an artist review with optional attached song IDs (preserves order).
    /// - Parameters:
    ///   - artist: Artist name being reviewed (item_id for artist reviews)
    ///   - review: Optional text
    ///   - rating: Optional rating
    ///   - attachedSongIds: Array of canonical song UUIDs to attach under the review
    func updateReview(for artist: String, review: String?, rating: Double?, attachedSongIds: [UUID], reviewTitle: String? = nil) async throws {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let reviewId = UUID().uuidString
        await MainActor.run {
            NotificationCenter.default.post(name: .reviewPostingStarted, object: reviewId)
        }
        isLoading = true
        defer { isLoading = false }
        do {
            try await updateArtistReviewAndRating(artist, review: review, rating: rating, attachedSongIds: attachedSongIds, reviewTitle: reviewTitle)
            self.error = nil
            await MainActor.run {
                NotificationCenter.default.post(name: .reviewCreated, object: nil)
                Analytics.shared.capture(.reviewCreated, properties: [
                    "item_type": "artist",
                    "has_review_text": (review?.isEmpty == false),
                    "has_rating": (rating != nil)
                ])
            }
            Task.detached(priority: .background) {
                do {
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                    let currentUserId = try await client.auth.session.user.id.uuidString
                    let latestReview = try await self.fetchReviewsForArtist(artist, limit: 10).first { $0.userId.lowercased() == currentUserId.lowercased() }
                    if let fav = latestReview {
                        await MainActor.run {
                            NotificationCenter.default.post(name: .reviewUpdated, object: fav)
                        }
                    } else {
                        await MainActor.run {
                            NotificationCenter.default.post(name: .reviewPostingFailed, object: nil)
                        }
                    }
                } catch {
                    await MainActor.run {
                        NotificationCenter.default.post(name: .reviewPostingFailed, object: error)
                    }
                }
            }
        } catch {
            let errorMessage = "Failed to update review: \(error.localizedDescription)"
            self.error = errorMessage
            await MainActor.run {
                NotificationCenter.default.post(name: .reviewPostingFailed, object: error)
            }
            throw error
        }
    }

    /// Update an artist review ensuring each attached song exists; stores canonical IDs in metadata
    /// Resilient: if a particular song fails to resolve, it will be skipped so posting still succeeds.
    func updateReview(for artist: String, review: String?, rating: Double?, attachedSongs: [Song], reviewTitle: String? = nil) async throws {
        var ids: [UUID] = []
        for song in attachedSongs {
            do {
                let cid = try await ensureSongExists(song)
                ids.append(cid)
            } catch {
                #if DEBUG
                print("[UnifiedReviewService] Skipping failed song attachment (\(song.title)) for artist=\(artist) error=\(error.localizedDescription)")
                #endif
                continue
            }
        }
        if ids.isEmpty {
            // No resolved attachments; preserve any existing attachments and still emit notifications via generic flow
            try await updateReview(for: artist, review: review, rating: rating, reviewTitle: reviewTitle)
        } else {
            try await updateReview(for: artist, review: review, rating: rating, attachedSongIds: ids, reviewTitle: reviewTitle)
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

    /// Load attached song IDs for the current user's album review from metadata
    func getAttachedSongIds(for album: Album) async -> [UUID] {
        guard let client = client else { return [] }
        do {
            let userId = try await client.auth.session.user.id
            // Find review id
            struct ReviewRow: Decodable { let id: String; let item_metadata: String? }
            let reviewRows: [ReviewRow] = try await client.database
                .from("reviews")
                .select("id,item_metadata")
                .eq("user_id", value: userId.uuidString)
                .eq("item_type", value: "album")
                .eq("item_id", value: album.id.uuidString)
                .limit(1)
                .execute()
                .value
            guard let reviewId = reviewRows.first?.id else {
                return []
            }
            // Prefer child table; if it errors or is empty, fallback to metadata
            do {
                struct AttachedRow: Decodable { let song_id: String }
                let attached: [AttachedRow] = try await client.database
                    .from("review_attached_songs")
                    .select("song_id")
                    .eq("review_id", value: reviewId)
                    .order("display_order", ascending: true)
                    .execute()
                    .value
                if !attached.isEmpty {
                    return attached.compactMap { UUID(uuidString: $0.song_id) }
                }
            } catch {
                // ignore and fallback to metadata
            }
            if let meta = reviewRows.first?.item_metadata,
               let data = meta.data(using: .utf8),
               let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let idStrings = json["attachedSongIds"] as? [String] {
                return idStrings.compactMap { UUID(uuidString: $0) }
            }
            return []
        } catch {
            return []
        }
    }

    /// Load attached song IDs for the current user's artist review - prefers child table, falls back to legacy JSONB
    func getAttachedSongIds(for artist: String) async -> [UUID] {
        guard let client = client else { return [] }
        do {
            let userId = try await client.auth.session.user.id
            struct ReviewRow: Decodable { let id: String; let item_metadata: String? }
            let reviewRows: [ReviewRow] = try await client.database
                .from("reviews")
                .select("id,item_metadata")
                .eq("user_id", value: userId.uuidString)
                .eq("item_type", value: "artist")
                .eq("item_id", value: artist)
                .limit(1)
                .execute()
                .value
            guard let reviewId = reviewRows.first?.id else { return [] }
            do {
                struct AttachedRow: Decodable { let song_id: String }
                let attached: [AttachedRow] = try await client.database
                    .from("review_attached_songs")
                    .select("song_id")
                    .eq("review_id", value: reviewId)
                    .order("display_order", ascending: true)
                    .execute()
                    .value
                if !attached.isEmpty {
                    return attached.compactMap { UUID(uuidString: $0.song_id) }
                }
            } catch {
                // ignore and fallback to metadata
            }
            if let meta = reviewRows.first?.item_metadata,
               let data = meta.data(using: .utf8),
               let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let idStrings = json["attachedSongIds"] as? [String] {
                return idStrings.compactMap { UUID(uuidString: $0) }
            }
            return []
        } catch {
            return []
        }
    }

    /// Fetch attached songs for a review by its id, ordered by display_order.
    /// Falls back to legacy metadata attachedSongIds when relational rows are missing.
    func fetchAttachedSongsByReviewId(_ reviewId: UUID) async -> [Song] {
        guard let client = client else { return [] }
        do {
            struct AttachedRow: Decodable { let song_id: String }
            let attached: [AttachedRow] = try await client.database
                .from("review_attached_songs")
                .select("song_id")
                .eq("review_id", value: reviewId.uuidString)
                .order("display_order", ascending: true)
                .execute()
                .value
            let ids: [UUID] = attached.compactMap { UUID(uuidString: $0.song_id) }
            if !ids.isEmpty {
                let songs = try await SupabaseService.shared.fetchSongsByIdsOrdered(ids)
                return songs
            }
            // Legacy fallback: read attachedSongIds from reviews.item_metadata by id
            struct ReviewRow: Decodable { let item_metadata: String? }
            let reviews: [ReviewRow] = try await client.database
                .from("reviews")
                .select("item_metadata")
                .eq("id", value: reviewId.uuidString)
                .limit(1)
                .execute()
                .value
            if let meta = reviews.first?.item_metadata,
               let data = meta.data(using: .utf8),
               let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let idStrings = json["attachedSongIds"] as? [String] {
                let legacyIds = idStrings.compactMap { UUID(uuidString: $0) }
                if !legacyIds.isEmpty {
                    return try await SupabaseService.shared.fetchSongsByIdsOrdered(legacyIds)
                }
            }
            return []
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
        
        // FIRST: Check if song already exists by platform IDs (Spotify/Apple Music) 
        // This prevents duplicate key violations on the spotify_id unique constraint
        if let spotifyId = song.spotifyId, !spotifyId.isEmpty {
            let existingBySpotify: [Song] = try await client.database
                .from("songs")
                .select()
                .eq("spotify_id", value: spotifyId)
                .limit(1)
                .execute()
                .value
            
            if let existingSong = existingBySpotify.first {
                // Song already exists with this Spotify ID, return its ID
                return existingSong.id
            }
        }
        
        if let appleMusicId = song.appleMusicId, !appleMusicId.isEmpty {
            let existingByApple: [Song] = try await client.database
                .from("songs")
                .select()
                .eq("apple_music_id", value: appleMusicId)
                .limit(1)
                .execute()
                .value
            
            if let existingSong = existingByApple.first {
                // Song already exists with this Apple Music ID, return its ID
                return existingSong.id
            }
        }
        
        // SECOND: Get canonical ID and check if it exists
        let canonicalSongId = try await MusicService.shared.getCanonicalSongId(for: song)
        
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
        
        // THIRD: Song doesn't exist anywhere, create it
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
    private func updateSongReviewAndRating(_ song: Song, review: String?, rating: Double?, reviewTitle: String? = nil) async throws {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        let userId = try await client.auth.session.user.id
        
        // Ensure the song exists in the songs table first
        let canonicalSongId = try await ensureSongExists(song)
        
        // Use the song's existing artwork URL directly (from listening history imports)
        // This preserves the correct artwork from Apple Music/Spotify APIs
        var albumArtUrl = song.albumArtUrl

        // Reuse existing review ID if it exists to avoid breaking FK relations (likes, comments)
        struct ReviewRow: Decodable { let id: String; let created_at: String?; let item_metadata: String? }
        let existingReviews: [ReviewRow] = try await client.database
            .from("reviews")
            .select("id,created_at,item_metadata,user_id")
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "song")
            .eq("item_id", value: canonicalSongId.uuidString)
            .limit(1)
            .execute()
            .value

        let reviewIdToUse = existingReviews.first?.id ?? UUID().uuidString
        let preservedCreatedAt = existingReviews.first?.created_at ?? Date().iso8601String

        // Start with existing metadata (if any) to avoid dropping keys, then update core fields
        var metadata: [String: Any] = [:]
        if let metaString = existingReviews.first?.item_metadata,
           let data = metaString.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            metadata = json
        }
        metadata["title"] = song.title
        metadata["artist"] = song.artist
        metadata["album"] = song.album
        metadata["albumArtUrl"] = albumArtUrl
        metadata["spotifyId"] = song.spotifyId ?? ""
        metadata["appleMusicId"] = song.appleMusicId ?? ""
        if let reviewTitle = reviewTitle, !reviewTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            metadata["reviewTitle"] = reviewTitle
        }
        // If this is an edit (existing row), stamp editedAt watermark and preserve previous review text
        if existingReviews.first != nil {
            metadata["editedAt"] = Date().iso8601String
            do {
                let prevOpt = try await getSongReview(song)
                if let prev = prevOpt, !prev.isEmpty { metadata["previousReview"] = prev }
            } catch {
                // ignore failures fetching previous text
            }
        }
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)

        let favorite = UserFavoriteInsert(
            id: reviewIdToUse,
            user_id: userId.uuidString,
            item_type: "song",
            item_id: canonicalSongId.uuidString,
            song_id: canonicalSongId.uuidString,
            display_order: 0,
            created_at: preservedCreatedAt,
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
    
    // MARK: - Artwork centralized in ArtworkService
    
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
    private func updateAlbumReviewAndRating(_ album: Album, review: String?, rating: Double?, attachedSongIds: [UUID]? = nil, reviewTitle: String? = nil) async throws {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        let albumId = album.id.uuidString
        
        // Try to find artwork centrally if the album doesn't have it
        var artworkUrl = album.artworkUrl
        if artworkUrl.isEmpty {
            let resolved = await ArtworkService.shared.resolveAlbumArtworkURL(
                albumName: album.title,
                artistName: album.artist,
                existingUrl: album.artworkUrl
            )
            artworkUrl = resolved?.absoluteString ?? album.artworkUrl
        }
        
        // Reuse existing review ID if present and merge existing metadata to preserve attachments unless explicitly changed
        struct ReviewRow: Decodable { let id: String; let created_at: String?; let item_metadata: String? }
        let existingReviews: [ReviewRow] = try await client.database
            .from("reviews")
            .select("id,user_id,created_at,item_metadata")
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "album")
            .eq("item_id", value: albumId)
            .limit(1)
            .execute()
            .value

        let reviewIdToUse = existingReviews.first?.id ?? UUID().uuidString
        let preservedCreatedAt = existingReviews.first?.created_at ?? Date().iso8601String

        // Start with existing metadata if present to avoid dropping keys like attachedSongIds
        var metadata: [String: Any] = [:]
        if let metaString = existingReviews.first?.item_metadata,
           let data = metaString.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            metadata = json
        }

        // Update core album fields
        metadata["title"] = album.title
        metadata["artist"] = album.artist
        metadata["artworkUrl"] = artworkUrl
        metadata["spotifyId"] = album.spotifyId ?? ""
        metadata["appleMusicId"] = album.appleMusicId ?? ""

        // Attachments: only overwrite when explicitly provided; preserve otherwise
        if let attachedSongIds = attachedSongIds {
            metadata["attachedSongIds"] = attachedSongIds.map { $0.uuidString }
        }

        // Review title: set when provided, otherwise preserve any existing value
        if let reviewTitle = reviewTitle, !reviewTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            metadata["reviewTitle"] = reviewTitle
        }

        // If editing existing, add editedAt watermark and original text
        if existingReviews.first != nil {
            metadata["editedAt"] = Date().iso8601String
            do {
                let prevOpt = try await getAlbumReview(album)
                if let prev = prevOpt, !prev.isEmpty { metadata["previousReview"] = prev }
            } catch {
                // ignore failures
            }
        }
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)

        let favorite = UserFavoriteInsert(
            id: reviewIdToUse,
            user_id: userId.uuidString,
            item_type: "album",
            item_id: albumId,
            display_order: 0,
            created_at: preservedCreatedAt,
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

        // Replace attachments in child table when explicitly provided
        if let attachedSongIds = attachedSongIds {
            try await replaceReviewAttachments(reviewId: reviewIdToUse, userId: userId, attachedSongIds: attachedSongIds)
        }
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
    private func updateArtistReviewAndRating(_ artist: String, review: String?, rating: Double?, attachedSongIds: [UUID]? = nil, reviewTitle: String? = nil) async throws {
        guard let client = client else {
            throw NSError(domain: "UnifiedReviewService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        
        // Reuse existing review ID if present to avoid breaking relations (likes, comments, reposts)
        struct ReviewIdRow: Decodable { let id: String; let created_at: String?; let item_metadata: String? }
        let existingReviews: [ReviewIdRow] = try await client.database
            .from("reviews")
            .select("id,user_id,created_at,item_metadata")
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "artist")
            .eq("item_id", value: artist)
            .limit(1)
            .execute()
            .value

        let reviewIdToUse = existingReviews.first?.id ?? UUID().uuidString
        print("[UnifiedReviewService] Updating artist review for \(artist) using id=\(reviewIdToUse)")
        let preservedCreatedAt = existingReviews.first?.created_at ?? Date().iso8601String

        // Build metadata for artist (store reviewTitle and optionally attachedSongIds), preserving existing metadata when not explicitly changed
        var metadata: [String: Any] = [:]
        if let metaString = existingReviews.first?.item_metadata,
           let data = metaString.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            metadata = json
        }
        if let attachedSongIds = attachedSongIds {
            metadata["attachedSongIds"] = attachedSongIds.map { $0.uuidString }
        }
        if let reviewTitle = reviewTitle, !reviewTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            metadata["reviewTitle"] = reviewTitle
        }
        // Stamp editedAt watermark when editing existing review and capture previous text
        if existingReviews.first != nil {
            metadata["editedAt"] = Date().iso8601String
            do {
                let prevOpt = try await getArtistReview(artist)
                if let prev = prevOpt, !prev.isEmpty { metadata["previousReview"] = prev }
            } catch {
                // ignore failures
            }
        }
        let metadataJson: String?
        if metadata.isEmpty {
            metadataJson = nil
        } else {
            let data = try JSONSerialization.data(withJSONObject: metadata)
            metadataJson = String(data: data, encoding: .utf8)
        }

        let favorite = UserFavoriteInsert(
            id: reviewIdToUse,
            user_id: userId.uuidString,
            item_type: "artist",
            item_id: artist,
            display_order: 0,
            created_at: preservedCreatedAt,
            item_metadata: metadataJson,
            title: artist,
            artist: artist,
            album: nil,
            review: review,
            rating: rating
        )
        
        do {
            try await client.database
                .from("reviews")
                .upsert(favorite, onConflict: "user_id,item_type,item_id")
                .execute()
            // Replace attachments when explicitly provided
            if let attachedSongIds = attachedSongIds {
                try await replaceReviewAttachments(reviewId: reviewIdToUse, userId: userId, attachedSongIds: attachedSongIds)
            }
        } catch {
            print("[UnifiedReviewService] Failed to upsert artist review for \(artist): \(error.localizedDescription)")
            throw error
        }
    }

    // Replace attachments for a review in the child table with a new ordered list
    private func replaceReviewAttachments(reviewId: String, userId: UUID, attachedSongIds: [UUID]) async throws {
        guard let client = client else { return }
        // Delete all existing then bulk insert new in order
        try await client.database
            .from("review_attached_songs")
            .delete()
            .eq("review_id", value: reviewId)
            .execute()

        if attachedSongIds.isEmpty { return }

        let inserts: [ReviewAttachedSongInsert] = attachedSongIds.enumerated().map { (index, id) in
            ReviewAttachedSongInsert(
                review_id: reviewId,
                user_id: userId.uuidString,
                song_id: id.uuidString,
                display_order: index,
                role: "favorite",
                confidence: nil
            )
        }
        try await client.database
            .from("review_attached_songs")
            .insert(inserts)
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

    // MARK: - Review Title Loaders
    func getReviewTitle<T>(for item: T) async -> String? {
        guard let client = client else { return nil }
        do {
            switch item {
            case let song as Song:
                let userId = try await client.auth.session.user.id
                let canonicalSongId = try await MusicService.shared.getCanonicalSongId(for: song)
                let rows: [UserFavorite] = try await client.database
                    .from("reviews")
                    .select("item_metadata")
                    .eq("user_id", value: userId.uuidString)
                    .eq("item_type", value: "song")
                    .eq("item_id", value: canonicalSongId.uuidString)
                    .limit(1)
                    .execute()
                    .value
                return Self.extractReviewTitle(from: rows.first?.itemMetadata)
            case let album as Album:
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
                return Self.extractReviewTitle(from: rows.first?.itemMetadata)
            case let artist as String:
                let userId = try await client.auth.session.user.id
                let rows: [UserFavorite] = try await client.database
                    .from("reviews")
                    .select("item_metadata")
                    .eq("user_id", value: userId.uuidString)
                    .eq("item_type", value: "artist")
                    .eq("item_id", value: artist)
                    .limit(1)
                    .execute()
                    .value
                return Self.extractReviewTitle(from: rows.first?.itemMetadata)
            default:
                return nil
            }
        } catch {
            return nil
        }
    }

    private static func extractReviewTitle(from jsonString: String?) -> String? {
        guard let jsonString = jsonString, let data = jsonString.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let t = json["reviewTitle"] as? String, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return t }
        return nil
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

public struct ReviewAttachedSongInsert: Encodable {
    let review_id: String
    let user_id: String
    let song_id: String
    let display_order: Int
    let role: String?
    let confidence: Double?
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
