import Foundation
import Supabase
import OSLog

// Song model lives in Models/Song.swift

private let logger = Logger(subsystem: "UserPlaylistService", category: "PlaylistCache")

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

    /// Cache the full track list for a playlist using the owner's platform tokens
    /// This is called automatically from `saveUserPlaylist` / `saveUserPlaylists` so that
    /// friends can later view the playlist without hitting the platform APIs.
    func cacheTracks(for playlist: Playlist) async throws {
        guard let client = client else { return }

        // Fetch tracks using the MusicServiceManager (uses owner tokens)
        let tracks = try await MusicServiceManager.shared.getPlaylistTracks(playlist)

        // Map to DB rows (positions are 0-based)
        let rows: [PlaylistTrackRow] = tracks.enumerated().map { (idx, song) in
            PlaylistTrackRow(
                playlist_id: playlist.id,
                position: idx,
                platform: playlist.platform,
                platform_track_id: song.spotifyId ?? song.appleMusicId ?? "",
                title: song.title,
                artist: song.artist,
                album: song.album.isEmpty ? nil : song.album,
                artwork_url: song.albumArtUrl.isEmpty ? nil : song.albumArtUrl
            )
        }

        // Upsert (overwrite existing positions in case playlist changed order)
        try await client.database
            .from("playlist_tracks")
            .upsert(rows, onConflict: "playlist_id, position")
            .execute()

        logger.debug("Cached \(rows.count) tracks for playlist \(playlist.id)")
    }

    /// Fetch cached tracks for a playlist (friend access path)
    func fetchCachedTracks(for playlistId: String) async throws -> [Song] {
        guard let client = client else { return [] }

        struct Row: Decodable {
            let position: Int
            let title: String
            let artist: String
            let album: String?
            let artwork_url: String?
        }

        let rows: [Row] = try await client.database
            .from("playlist_tracks")
            .select()
            .eq("playlist_id", value: playlistId)
            .order("position", ascending: true)
            .execute()
            .value

        return rows.enumerated().map { (idx, r) in
            Song(
                id: UUID(),
                title: r.title,
                artist: r.artist,
                album: r.album ?? "",
                albumArtUrl: r.artwork_url ?? "",
                duration: 0,
                genre: nil,
                releaseDate: nil,
                createdAt: Date(),
                spotifyId: nil,
                appleMusicId: nil,
                previewUrl: nil,
                externalUrls: nil,
                playedAt: nil,
                isrc: nil,
                about: nil
            )
        }
    }
 
    /// Save a user's selected playlist to the database
    func saveUserPlaylist(_ playlist: Playlist, for userId: String) async throws {
        guard let client = client else {
            throw NSError(domain: "UserPlaylistService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Service not initialized"])
        }
        
        let userPlaylist = UserPlaylistRecord(
            user_id: userId,  // Use string directly instead of UUID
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

        // Cache tracks so friends can view later
        Task {
            try? await cacheTracks(for: playlist)
        }
    }
    
    /// Save multiple user playlists to the database
    func saveUserPlaylists(_ playlists: [Playlist], for userId: String) async throws {
        guard let client = client else {
            throw NSError(domain: "UserPlaylistService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Service not initialized"])
        }
        
        print("💾 [UserPlaylistService] Saving \(playlists.count) playlists for user \(userId)")
        
        // Validate user ID format
        guard !userId.isEmpty else {
            throw NSError(domain: "UserPlaylistService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Empty user ID"])
        }
        
        let userPlaylists = playlists.compactMap { playlist -> UserPlaylistRecord? in
            // Validate required fields
            guard !playlist.id.isEmpty,
                  !playlist.name.isEmpty,
                  !playlist.platform.isEmpty,
                  !playlist.platformId.isEmpty else {
                print("⚠️ [UserPlaylistService] Skipping playlist with missing required fields: \(playlist.name)")
                return nil
            }
            
            return UserPlaylistRecord(
                user_id: userId,  // Use string directly instead of UUID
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
        
        print("💾 [UserPlaylistService] Created \(userPlaylists.count) UserPlaylistRecord objects")
        
        // Check if we have valid data to insert
        guard !userPlaylists.isEmpty else {
            print("⚠️ [UserPlaylistService] No valid playlists to save, clearing existing entries")
            try await clearUserPlaylists(for: userId)
            return
        }
        
        do {
            try await client.database
                .from("user_playlists")
                .upsert(userPlaylists, onConflict: "user_id, playlist_id")
                .execute()
            
            print("✅ [UserPlaylistService] Successfully saved playlists to database")
        } catch {
            print("❌ [UserPlaylistService] Failed to save playlists: \(error)")
            print("   Error details: \(error.localizedDescription)")
            throw error
        }

        // Cache tracks in background
        Task {
            for p in playlists {
                try? await cacheTracks(for: p)
            }
        }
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
        
        print("🔄 [UserPlaylistService] Syncing playlists for user \(userId)")
        print("   Selected playlist IDs: \(selectedPlaylistIds)")
        
        // Validate user ID first
        guard !userId.isEmpty else {
            print("❌ [UserPlaylistService] Empty user ID provided")
            throw NSError(domain: "UserPlaylistService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Empty user ID"])
        }
        
        // Handle case where no playlists are selected
        if selectedPlaylistIds.isEmpty {
            print("🔄 [UserPlaylistService] No playlists selected, clearing database entries")
            try await clearUserPlaylists(for: userId)
            return
        }
        
        do {
            // Get all available playlists from music platforms
            let allPlaylists = try await MusicServiceManager.shared.getUserPlaylists()
            print("   Available playlists: \(allPlaylists.count)")
            
            // Filter to only selected playlists
            let selectedPlaylists = allPlaylists.filter { selectedPlaylistIds.contains($0.id) }
            print("   Selected playlists to sync: \(selectedPlaylists.count)")
            
            // Save selected playlists to database
            try await saveUserPlaylists(selectedPlaylists, for: userId)
            print("✅ [UserPlaylistService] Successfully synced \(selectedPlaylists.count) playlists")
            
        } catch {
            print("❌ [UserPlaylistService] Error during sync: \(error.localizedDescription)")
            throw error
        }
    }
}

// MARK: - Database Record Structure

struct UserPlaylistRecord: Codable {
    let user_id: String  // Changed from UUID to String to match database expectations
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

// MARK: - DB Row

struct PlaylistTrackRow: Codable {
    let playlist_id: String
    let position: Int
    let platform: String
    let platform_track_id: String
    let title: String
    let artist: String
    let album: String?
    let artwork_url: String?
} 