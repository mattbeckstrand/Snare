import Foundation
import Supabase

@MainActor
class ReviewService {
    static let shared = ReviewService()
    
    private let client: SupabaseClient
    private let supabaseUrl = AppConfig.shared.supabaseUrl
    private let supabaseKey = AppConfig.shared.supabaseAnonKey
    
    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
    }
    
    // MARK: - Review Operations
    
    // MARK: - Song Operations
    
    func updateSongReview(_ song: Song, review: String) async throws {
        let userId = try await client.auth.session.user.id
        
        // Prepare metadata
        let metadata: [String: Any] = [
            "title": song.title,
            "artist": song.artist,
            "album": song.album,
            "albumArtUrl": song.albumArtUrl,
            "spotifyId": song.spotifyId ?? "",
            "appleMusicId": song.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Use upsert to create or update the favorite with review
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "song",
            item_id: song.id.uuidString,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            review: review,
            rating: nil as Int?
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func updateSongRating(_ song: Song, rating: Int) async throws {
        let userId = try await client.auth.session.user.id
        
        // Prepare metadata
        let metadata: [String: Any] = [
            "title": song.title,
            "artist": song.artist,
            "album": song.album,
            "albumArtUrl": song.albumArtUrl,
            "spotifyId": song.spotifyId ?? "",
            "appleMusicId": song.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Use upsert to create or update the favorite with rating
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "song",
            item_id: song.id.uuidString,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            review: nil as String?,
            rating: rating
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func updateSongReviewAndRating(_ song: Song, review: String?, rating: Int?) async throws {
        let userId = try await client.auth.session.user.id
        
        // Prepare metadata
        let metadata: [String: Any] = [
            "title": song.title,
            "artist": song.artist,
            "album": song.album,
            "albumArtUrl": song.albumArtUrl,
            "spotifyId": song.spotifyId ?? "",
            "appleMusicId": song.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Use upsert to create or update the favorite with review and rating
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "song",
            item_id: song.id.uuidString,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            review: review,
            rating: rating
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    // MARK: - Album Operations
    
    func updateAlbumReview(_ album: Album, review: String) async throws {
        let userId = try await client.auth.session.user.id
        
        // Use album ID for consistency with MusicService
        let albumId = album.id.uuidString
        
        print("[DEBUG] updateAlbumReview - Album: '\(album.title)' by '\(album.artist)'")
        print("[DEBUG] updateAlbumReview - Album ID: \(albumId)")
        print("[DEBUG] updateAlbumReview - Review text: '\(review)'")
        print("[DEBUG] updateAlbumReview - User ID: \(userId.uuidString)")
        
        // Prepare metadata
        let metadata: [String: Any] = [
            "title": album.title,
            "artist": album.artist,
            "artworkUrl": album.artworkUrl,
            "spotifyId": album.spotifyId ?? "",
            "appleMusicId": album.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Use upsert to create or update the favorite with review
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "album",
            item_id: albumId,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            review: review,
            rating: nil as Int?
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
        
        print("[DEBUG] updateAlbumReview - Successfully updated album review")
        
        // Verify the update by reading it back
        let verification = try await getAlbumReview(album)
        print("[DEBUG] updateAlbumReview - Verification read back: '\(verification ?? "nil")'")
    }
    
    func updateAlbumRating(_ album: Album, rating: Int) async throws {
        let userId = try await client.auth.session.user.id
        
        // Prepare metadata
        let metadata: [String: Any] = [
            "title": album.title,
            "artist": album.artist,
            "artworkUrl": album.artworkUrl,
            "spotifyId": album.spotifyId ?? "",
            "appleMusicId": album.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Use album ID for consistency with MusicService
        let albumId = album.id.uuidString
        
        // Use upsert to create or update the favorite with rating
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "album",
            item_id: albumId,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            review: nil as String?,
            rating: rating
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func updateAlbumReviewAndRating(_ album: Album, review: String?, rating: Int?) async throws {
        let userId = try await client.auth.session.user.id
        
        // Prepare metadata
        let metadata: [String: Any] = [
            "title": album.title,
            "artist": album.artist,
            "artworkUrl": album.artworkUrl,
            "spotifyId": album.spotifyId ?? "",
            "appleMusicId": album.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Use album ID for consistency with MusicService
        let albumId = album.id.uuidString
        
        // Use upsert to create or update the favorite with review and rating
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "album",
            item_id: albumId,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            review: review,
            rating: rating
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func updateArtistReview(_ artist: String, review: String) async throws {
        let userId = try await client.auth.session.user.id
        
        // Use upsert to create or update the favorite with review
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "artist",
            item_id: artist,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: nil as String?,
            review: review,
            rating: nil as Int?
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func updateArtistRating(_ artist: String, rating: Int) async throws {
        let userId = try await client.auth.session.user.id
        
        // Use upsert to create or update the favorite with rating
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "artist",
            item_id: artist,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: nil as String?,
            review: nil as String?,
            rating: rating
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func updateArtistReviewAndRating(_ artist: String, review: String?, rating: Int?) async throws {
        let userId = try await client.auth.session.user.id
        
        // Use upsert to create or update the favorite with review and rating
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "artist",
            item_id: artist,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: nil as String?,
            review: review,
            rating: rating
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func getSongReview(_ song: Song) async throws -> String? {
        let userId = try await client.auth.session.user.id
        let favorites: [UserFavorite] = try await client.database
            .from("user_favorites")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "song")
            .eq("item_id", value: song.id.uuidString)
            .execute()
            .value
        
        return favorites.first?.review
    }
    
    func getSongRating(_ song: Song) async throws -> Int? {
        let userId = try await client.auth.session.user.id
        
        print("[DEBUG] getSongRating - Song: '\(song.title)' by '\(song.artist)'")
        print("[DEBUG] getSongRating - Song ID: \(song.id.uuidString)")
        print("[DEBUG] getSongRating - User ID: \(userId.uuidString)")
        
        let favorites: [UserFavorite] = try await client.database
            .from("user_favorites")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "song")
            .eq("item_id", value: song.id.uuidString)
            .execute()
            .value
        
        let rating = favorites.first?.rating
        print("[DEBUG] getSongRating - Found \(favorites.count) song favorites")
        print("[DEBUG] getSongRating - Rating: \(rating ?? 0)")
        
        return rating
    }
    
    func getAlbumReview(_ album: Album) async throws -> String? {
        let userId = try await client.auth.session.user.id
        
        // Use album ID for consistency with MusicService
        let albumId = album.id.uuidString
        
        print("[DEBUG] getAlbumReview - Album: '\(album.title)' by '\(album.artist)'")
        print("[DEBUG] getAlbumReview - Album ID: \(albumId)")
        print("[DEBUG] getAlbumReview - User ID: \(userId.uuidString)")
        
        let favorites: [UserFavorite] = try await client.database
            .from("user_favorites")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "album")
            .eq("item_id", value: albumId)
            .execute()
            .value
        
        let review = favorites.first?.review
        print("[DEBUG] getAlbumReview - Found \(favorites.count) album favorites")
        print("[DEBUG] getAlbumReview - Review: '\(review ?? "nil")'")
        
        return review
    }
    
    func getAlbumRating(_ album: Album) async throws -> Int? {
        let userId = try await client.auth.session.user.id
        
        // Use album ID for consistency with MusicService
        let albumId = album.id.uuidString
        
        print("[DEBUG] getAlbumRating - Album: '\(album.title)' by '\(album.artist)'")
        print("[DEBUG] getAlbumRating - Album ID: \(albumId)")
        print("[DEBUG] getAlbumRating - User ID: \(userId.uuidString)")
        
        let favorites: [UserFavorite] = try await client.database
            .from("user_favorites")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "album")
            .eq("item_id", value: albumId)
            .execute()
            .value
        
        let rating = favorites.first?.rating
        print("[DEBUG] getAlbumRating - Found \(favorites.count) album favorites")
        print("[DEBUG] getAlbumRating - Rating: \(rating ?? 0)")
        
        return rating
    }
    
    func getArtistReview(_ artist: String) async throws -> String? {
        let userId = try await client.auth.session.user.id
        let favorites: [UserFavorite] = try await client.database
            .from("user_favorites")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "artist")
            .eq("item_id", value: artist)
            .execute()
            .value
        
        return favorites.first?.review
    }
    
    func getArtistRating(_ artist: String) async throws -> Int? {
        let userId = try await client.auth.session.user.id
        
        print("[DEBUG] getArtistRating - Artist: '\(artist)'")
        print("[DEBUG] getArtistRating - User ID: \(userId.uuidString)")
        
        let favorites: [UserFavorite] = try await client.database
            .from("user_favorites")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "artist")
            .eq("item_id", value: artist)
            .execute()
            .value
        
        let rating = favorites.first?.rating
        print("[DEBUG] getArtistRating - Found \(favorites.count) artist favorites")
        print("[DEBUG] getArtistRating - Rating: \(rating ?? 0)")
        
        return rating
    }
}

// MARK: - Supporting Data Structures

public struct UserFavoriteInsert: Encodable {
    let id: String
    let user_id: String
    let item_type: String
    let item_id: String
    let display_order: Int
    let created_at: String
    let item_metadata: String?
    let review: String?
    let rating: Int?
}
