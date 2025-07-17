import Foundation
import Supabase

@MainActor
class UserPlaylistService: ObservableObject {
    static let shared = UserPlaylistService()
    
    private let client: SupabaseClient?
    private let supabaseUrl: String
    private let supabaseKey: String
    
    private init() {
        // Store configuration values
        supabaseUrl = AppConfig.shared.supabaseUrl
        supabaseKey = AppConfig.shared.supabaseAnonKey
        
        // Check if configuration is valid
        guard AppConfig.shared.isConfigurationValid else {
            self.client = nil
            return
        }
        
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            self.client = nil
            return
        }
        
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
    }
    
    // MARK: - User Playlist Operations
    
    /// Save a user's selected playlist to the database
    func saveUserPlaylist(_ playlist: Playlist, for userId: String) async throws {
        guard let client = client else {
            throw NSError(domain: "UserPlaylistService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Service not initialized"])
        }
        
        let userPlaylist = UserPlaylistRecord(
            user_id: UUID(uuidString: userId) ?? UUID(),
            playlist_id: playlist.id,
            playlist_name: playlist.name,
            playlist_description: playlist.description,
            playlist_artwork_url: playlist.artworkUrl,
            playlist_owner: playlist.owner,
            platform: playlist.platform,
            platform_playlist_id: playlist.platformId,
            track_count: playlist.trackCount,
            is_public: playlist.isPublic,
            created_at: Date(),
            updated_at: Date()
        )
        
        try await client.database
            .from("user_playlists")
            .upsert(userPlaylist, onConflict: "user_id, playlist_id")
            .execute()
    }
    
    /// Save multiple user playlists to the database
    func saveUserPlaylists(_ playlists: [Playlist], for userId: String) async throws {
        guard let client = client else {
            throw NSError(domain: "UserPlaylistService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Service not initialized"])
        }
        
        let userPlaylists = playlists.map { playlist in
            UserPlaylistRecord(
                user_id: UUID(uuidString: userId) ?? UUID(),
                playlist_id: playlist.id,
                playlist_name: playlist.name,
                playlist_description: playlist.description,
                playlist_artwork_url: playlist.artworkUrl,
                playlist_owner: playlist.owner,
                platform: playlist.platform,
                platform_playlist_id: playlist.platformId,
                track_count: playlist.trackCount,
                is_public: playlist.isPublic,
                created_at: Date(),
                updated_at: Date()
            )
        }
        
        try await client.database
            .from("user_playlists")
            .upsert(userPlaylists, onConflict: "user_id, playlist_id")
            .execute()
    }
    
    /// Fetch user's selected playlists from the database
    func fetchUserPlaylists(for userId: String) async throws -> [Playlist] {
        guard let client = client else {
            throw NSError(domain: "UserPlaylistService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Service not initialized"])
        }
        
        let userPlaylists: [UserPlaylistRecord] = try await client.database
            .from("user_playlists")
            .select()
            .eq("user_id", value: userId)
            .order("created_at", ascending: false)
            .execute()
            .value
        
        return userPlaylists.map { record in
            Playlist(
                id: record.playlist_id,
                name: record.playlist_name,
                description: record.playlist_description,
                artworkUrl: record.playlist_artwork_url,
                owner: record.playlist_owner,
                platform: record.platform,
                platformId: record.platform_playlist_id,
                trackCount: record.track_count,
                isPublic: record.is_public,
                createdAt: record.created_at,
                updatedAt: record.updated_at
            )
        }
    }
    
    /// Remove a playlist from user's selected playlists
    func removeUserPlaylist(playlistId: String, for userId: String) async throws {
        guard let client = client else {
            throw NSError(domain: "UserPlaylistService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Service not initialized"])
        }
        
        try await client.database
            .from("user_playlists")
            .delete()
            .eq("user_id", value: userId)
            .eq("playlist_id", value: playlistId)
            .execute()
    }
    
    /// Remove multiple playlists from user's selected playlists
    func removeUserPlaylists(playlistIds: [String], for userId: String) async throws {
        guard let client = client else {
            throw NSError(domain: "UserPlaylistService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Service not initialized"])
        }
        
        try await client.database
            .from("user_playlists")
            .delete()
            .eq("user_id", value: userId)
            .in("playlist_id", values: playlistIds)
            .execute()
    }
    
    /// Clear all user's selected playlists
    func clearUserPlaylists(for userId: String) async throws {
        guard let client = client else {
            throw NSError(domain: "UserPlaylistService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Service not initialized"])
        }
        
        try await client.database
            .from("user_playlists")
            .delete()
            .eq("user_id", value: userId)
            .execute()
    }
    
    /// Sync user's selected playlists from UserDefaults to database
    func syncUserPlaylistsFromUserDefaults(for userId: String) async throws {
        let selectedPlaylistIds = UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds") ?? []
        
        // Get all available playlists from music platforms
        let allPlaylists = try await MusicServiceManager.shared.getUserPlaylists()
        
        // Filter to only selected playlists
        let selectedPlaylists = allPlaylists.filter { selectedPlaylistIds.contains($0.id) }
        
        // Save selected playlists to database
        try await saveUserPlaylists(selectedPlaylists, for: userId)
    }
}

// MARK: - Database Record Structure

struct UserPlaylistRecord: Codable {
    let user_id: UUID
    let playlist_id: String
    let playlist_name: String
    let playlist_description: String?
    let playlist_artwork_url: String?
    let playlist_owner: String?
    let platform: String
    let platform_playlist_id: String
    let track_count: Int
    let is_public: Bool
    let created_at: Date
    let updated_at: Date
    
    enum CodingKeys: String, CodingKey {
        case user_id
        case playlist_id
        case playlist_name
        case playlist_description
        case playlist_artwork_url
        case playlist_owner
        case platform
        case platform_playlist_id
        case track_count
        case is_public
        case created_at
        case updated_at
    }
} 