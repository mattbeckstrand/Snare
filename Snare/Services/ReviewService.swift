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
    
    // Helper method to create consistent album identifier
    private func createAlbumIdentifier(_ album: Album) throws -> String {
        // Use only essential fields that uniquely identify an album
        let albumData: [String: Any] = [
            "title": album.title,
            "artist": album.artist,
            "artworkUrl": album.artworkUrl
        ]
        
        let jsonData = try JSONSerialization.data(withJSONObject: albumData)
        guard let jsonString = String(data: jsonData, encoding: .utf8) else {
            throw NSError(domain: "ReviewService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Failed to serialize album data"])
        }
        
        print("[DEBUG] Created album identifier for '\(album.title)' by '\(album.artist)': \(jsonString)")
        return jsonString
    }
    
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
            rating: nil
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func updateAlbumReview(_ album: Album, review: String) async throws {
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
        
        // Use consistent album identifier
        let albumIdentifier = try createAlbumIdentifier(album)
        
        print("[DEBUG] Updating album review with identifier: \(albumIdentifier)")
        
        // Use upsert to create or update the favorite with review
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "album",
            item_id: albumIdentifier,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            review: review,
            rating: nil
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
        
        print("[DEBUG] Successfully updated album review")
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
            item_metadata: nil,
            review: review,
            rating: nil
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
    
    func getAlbumReview(_ album: Album) async throws -> String? {
        let userId = try await client.auth.session.user.id
        
        // Use consistent album identifier
        let albumIdentifier = try createAlbumIdentifier(album)
        
        print("[DEBUG] Looking for album review with identifier: \(albumIdentifier)")
        
        let favorites: [UserFavorite] = try await client.database
            .from("user_favorites")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "album")
            .eq("item_id", value: albumIdentifier)
            .execute()
            .value
        
        let review = favorites.first?.review
        print("[DEBUG] Found \(favorites.count) album favorites, review: \(review ?? "nil")")
        
        return review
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
}

// MARK: - Supporting Data Structures

struct UserFavoriteInsert: Encodable {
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

extension Date {
    var iso8601String: String {
        ISO8601DateFormatter().string(from: self)
    }
}