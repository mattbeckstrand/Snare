import Foundation
import Supabase

@MainActor
class MusicService {
    static let shared = MusicService()

    private let client: SupabaseClient?
    @Published var initializationError: String?

    private init() {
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

    // MARK: - Song Operations
    
    /// Verifies if a song exists in the database by its unique identifier or title/artist
    func verifySongExists(song: Song) async throws -> Bool {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        // First check by ISRC if available
        if let isrc = song.isrc, !isrc.isEmpty {
            let response: [Song] = try await client.database
                .from("songs")
                .select()
                .eq("isrc", value: isrc)
                .limit(1)
                .execute()
                .value
            if !response.isEmpty { return true }
        }
        
        // Then check by platform IDs
        if let appleMusicId = song.appleMusicId, !appleMusicId.isEmpty {
            let response: [Song] = try await client.database
                .from("songs")
                .select()
                .eq("apple_music_id", value: appleMusicId)
                .limit(1)
                .execute()
                .value
            if !response.isEmpty { return true }
        }
        
        if let spotifyId = song.spotifyId, !spotifyId.isEmpty {
            let response: [Song] = try await client.database
                .from("songs")
                .select()
                .eq("spotify_id", value: spotifyId)
                .limit(1)
                .execute()
                .value
            if !response.isEmpty { return true }
        }
        
        // Check by exact UUID
        let response: [Song] = try await client.database
            .from("songs")
            .select()
            .eq("id", value: song.id.uuidString)
            .limit(1)
            .execute()
            .value
        if !response.isEmpty { return true }
        
        // Finally, check by title and artist to catch duplicates
        let existingSongs = try await findExactMatchingSongs(title: song.title, artist: song.artist)
        return !existingSongs.isEmpty
    }

    // Add a struct for song metadata (no playedAt)
    struct SongMetadata: Codable {
        let id: UUID
        let title: String
        let artist: String
        let album: String
        let albumArtUrl: String
        let duration: Double
        let genre: String?
        let releaseDate: Date?
        let createdAt: Date
        let spotifyId: String?
        let appleMusicId: String?
        let previewUrl: String?
        let externalUrls: [String: String]?
        let isrc: String?
        let artistIDs: [String]?
        let artistNames: [String]?
        
        enum CodingKeys: String, CodingKey {
            case id
            case title
            case artist
            case album
            case albumArtUrl = "album_art_url"
            case duration
            case genre
            case releaseDate = "release_date"
            case createdAt = "created_at"
            case spotifyId = "spotify_id"
            case appleMusicId = "apple_music_id"
            case previewUrl = "preview_url"
            case externalUrls = "external_urls"
            case isrc
            case artistIDs = "artist_ids"
            case artistNames = "artist_names"
        }
    }

    /// Upserts a song using the correct unique identifier and improved duplicate detection
    func storeSong(_ song: Song) async throws {
        
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        // First priority: Check if we already have this song by ISRC
        if let isrc = song.isrc, !isrc.isEmpty {
            let existing: [Song] = try await client.database
                .from("songs")
                .select()
                .eq("isrc", value: isrc)
                .limit(1)
                .execute()
                .value
            if !existing.isEmpty {
                return
            }
        } else {
        }
        
        // Second priority: Check by platform ID
        if let appleMusicId = song.appleMusicId, !appleMusicId.isEmpty {
            let existing: [Song] = try await client.database
                .from("songs")
                .select()
                .eq("apple_music_id", value: appleMusicId)
                .limit(1)
                .execute()
                .value
            if !existing.isEmpty {
                return
            }
        }
        
        if let spotifyId = song.spotifyId, !spotifyId.isEmpty {
            let existing: [Song] = try await client.database
                .from("songs")
                .select()
                .eq("spotify_id", value: spotifyId)
                .limit(1)
                .execute()
                .value
            if !existing.isEmpty {
                return
            }
        }
        
        // Final fallback: Check for existing songs with same title and artist to prevent duplicates
        let existingSongs = try await findExistingSongs(title: song.title, artist: song.artist)
        if let existingSong = existingSongs.first {
            
            // Update the existing song with new platform ID or ISRC if it doesn't have one
            var needsUpdate = false
            var updateData: [String: String] = [:]
            
            if let isrc = song.isrc, existingSong.isrc == nil {
                updateData["isrc"] = isrc
                needsUpdate = true
            }
            
            if song.appleMusicId != nil && existingSong.appleMusicId == nil {
                updateData["apple_music_id"] = song.appleMusicId
                needsUpdate = true
            }
            
            if let spotifyId = song.spotifyId, existingSong.spotifyId == nil {
                updateData["spotify_id"] = spotifyId
                needsUpdate = true
            }
            
            if needsUpdate {
                try await client.database
                    .from("songs")
                    .update(updateData)
                    .eq("id", value: existingSong.id.uuidString)
                    .execute()
            }
            return
        }
        
        // No existing song found, create new one
        let songMeta = SongMetadata(
            id: song.id,
            title: song.title,
            artist: song.artist,
            album: song.album,
            albumArtUrl: song.albumArtUrl,
            duration: song.duration,
            genre: song.genre,
            releaseDate: song.releaseDate,
            createdAt: song.createdAt,
            spotifyId: song.spotifyId,
            appleMusicId: song.appleMusicId,
            previewUrl: song.previewUrl,
            externalUrls: song.externalUrls,
            isrc: song.isrc,
            artistIDs: song.artistIDs,
            artistNames: song.artistNames
        )
        
        #if DEBUG
        #endif
        
        
        try await client.database
            .from("songs")
            .insert(songMeta)
            .execute()
        
    }
    
    /// Find existing songs by exact title/artist match (case-insensitive)
    func findExactMatchingSongs(title: String, artist: String) async throws -> [Song] {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let similarSongs: [Song] = try await client.database
            .from("songs")
            .select()
            .ilike("title", pattern: title)
            .ilike("artist", pattern: artist)
            .execute()
            .value

        return similarSongs.filter { existingSong in
                let titleMatch = existingSong.title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                let artistMatch = existingSong.artist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                let searchTitle = title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                let searchArtist = artist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                
                return titleMatch == searchTitle && artistMatch == searchArtist
            }
    }
    
    /// Find existing songs by ISRC
    func findSongByISRC(_ isrc: String) async throws -> Song? {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let songs: [Song] = try await client.database
            .from("songs")
            .select()
            .eq("isrc", value: isrc)
            .limit(1)
            .execute()
            .value
        return songs.first
    }
    
    /// Update a song's ISRC code in the database
    func updateSongISRC(songId: UUID, isrc: String) async throws {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        let updateData = ["isrc": isrc]
        
        try await client.database
            .from("songs")
            .update(updateData)
            .eq("id", value: songId.uuidString)
            .execute()
        
        print("✅ Updated ISRC for song \(songId): \(isrc)")
    }
    
    /// Simple method to find existing songs by title/artist match (for compatibility)
    func findExistingSongs(title: String, artist: String) async throws -> [Song] {
        return try await findExactMatchingSongs(title: title, artist: artist)
    }
    
    /// Normalize artwork URLs to be cross-user compatible
    private func normalizeArtworkUrl(song: Song) -> String {
        // If it's a user-specific Apple Music URL, return empty to trigger fallback
        if song.albumArtUrl.hasPrefix("musicKit://") {
            return ""
        }
        return song.albumArtUrl
    }
    
    func getRecentSongs(limit: Int = 50) async throws -> [Song] {
        guard let userId = (try? await client?.auth.session.user.id.uuidString) else { return [] }
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let response: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, song:songs(*)")
            .eq("user_id", value: userId)
            .order("timestamp", ascending: false)
            .limit(limit)
            .execute()
            .value
        
        return response.compactMap { $0.song }
    }
    
    func getSongsInDateRange(startDate: Date, endDate: Date) async throws -> [Song] {
        return [] // Placeholder
    }
    
    func getSongsByArtist(_ artist: String) async throws -> [Song] {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        return try await client.database.from("songs").select().ilike("artist", value: "%\(artist)%").execute().value
    }
    
    func getSongsByAlbum(_ album: String) async throws -> [Song] {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        return try await client.database.from("songs").select().ilike("album", value: "%\(album)%").execute().value
    }

    func fetchSong(id: UUID) async throws -> Song {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        return try await client.database.from("songs").select().eq("id", value: id.uuidString).single().execute().value
    }

    // MARK: - Favorites Operations

    /// Enhanced favorite songs retrieval with better song reconstruction
    func getFavoriteSongs() async throws -> [Song] {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        let favorites: [UserFavorite] = try await fetchFavorites(userId: userId, itemType: "song")

        var songs: [Song] = []
        for favorite in favorites {
            // Try to get the actual song from database first
            if let songId = UUID(uuidString: favorite.itemId),
               let actualSong = try? await fetchSong(id: songId) {
                songs.append(actualSong)
                continue
            }
            
            // Fallback: reconstruct from favorite metadata
            var albumArtUrl: String = ""
            var title: String = ""
            var artist: String = ""
            var album: String = ""
            
            if let metadataString = favorite.itemMetadata,
               let metadataData = metadataString.data(using: .utf8),
               let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] {
                albumArtUrl = metadata["albumArtUrl"] as? String ?? ""
                title = metadata["title"] as? String ?? ""
                artist = metadata["artist"] as? String ?? ""
                album = metadata["album"] as? String ?? ""
            }
            
            if title.isEmpty { title = favorite.title ?? "Unknown Song" }
            if artist.isEmpty { artist = favorite.artist ?? "Unknown Artist" }
            if album.isEmpty { album = favorite.album ?? "Unknown Album" }
            
            let id = UUID(uuidString: favorite.itemId) ?? UUID()
            let song = Song(
                id: id,
                title: title,
                artist: artist,
                album: album,
                albumArtUrl: albumArtUrl,
                duration: 0,
                genre: nil as String?,
                releaseDate: nil as Date?,
                createdAt: Date(),
                spotifyId: nil as String?,
                appleMusicId: nil as String?,
                previewUrl: nil as String?,
                externalUrls: nil as [String: String]?,
                playedAt: nil as Date?,
                isrc: nil as String?
            )
            songs.append(song)
        }
        return songs
    }
    
    func getFavoriteAlbums() async throws -> [Album] {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        let favorites: [UserFavorite] = try await fetchFavorites(userId: userId, itemType: "album")

        var albums: [Album] = []
        for favorite in favorites {
            var artworkUrl: String = ""
            var title: String = ""
            var artist: String = ""
            if let metadataString = favorite.itemMetadata,
               let metadataData = metadataString.data(using: .utf8),
               let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] {
                artworkUrl = metadata["artworkUrl"] as? String ?? ""
                title = metadata["title"] as? String ?? ""
                artist = metadata["artist"] as? String ?? ""
            }
            if title.isEmpty { title = favorite.title ?? "" }
            if artist.isEmpty { artist = favorite.artist ?? "" }
            
            // Use the item_id as the album ID (should be a UUID string)
            let id = UUID(uuidString: favorite.itemId) ?? UUID()
            let album = Album(
                id: id,
                title: title,
                artist: artist,
                artworkUrl: artworkUrl,
                releaseDate: nil as Date?,
                totalTracks: nil as Int?,
                genres: nil as [String]?,
                createdAt: Date(),
                appleMusicId: nil as String?,
                spotifyId: nil as String?,
                previewUrl: nil as String?,
                externalUrls: nil as [String: String]?
            )
            albums.append(album)
        }
        return albums
    }
    
    func getFavoriteArtists(for userId: UUID) async throws -> [Artist] {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let favorites: [UserFavorite] = try await fetchFavorites(userId: userId, itemType: "artist")
        
        // Map UserFavorite to your Artist model
        return favorites.compactMap { favorite in
            // Assuming 'item_id' is the artist name and you might have artwork in metadata
            let artistName = favorite.itemId
            var artworkUrl: String? = nil
            if let metadata = favorite.itemMetadata,
               let data = metadata.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let url = json["artistArtUrl"] as? String {
                artworkUrl = url
            }
            
            // Note: The 'id' for the Artist model should be stable. Using the name is okay
            // if names are unique, but a dedicated artist ID from your backend is better.
            return Artist(id: artistName, name: artistName, artworkURL: artworkUrl, genres: nil)
        }
    }

    func addFavoriteSong(_ song: Song) async throws {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        
        // Store the song in the songs table using the proper storeSong method
        try await storeSong(song)
        
        // Get the canonical song ID from the database (in case we found an existing song)
        let canonicalSongId = try await getCanonicalSongId(for: song)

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

        // Use upsert to prevent duplicates
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString, 
            user_id: userId.uuidString, 
            item_type: "song", 
            item_id: canonicalSongId.uuidString, 
            song_id: canonicalSongId.uuidString, 
            display_order: 0, 
            created_at: Date().iso8601String, 
            item_metadata: metadataJson, 
            title: song.title,           // ✅ Add title
            artist: song.artist,         // ✅ Add artist  
            album: song.album,           // ✅ Add album
            review: nil as String?,
            rating: nil
        )
        
        try await client.database
            .from("reviews")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func addFavoriteAlbum(_ album: Album) async throws {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        // Prepare metadata
        let metadata: [String: Any] = [
            "title": album.title, 
            "artist": album.artist, 
            "albumArtUrl": album.artworkUrl ?? "", // Use albumArtUrl for consistency
            "spotifyId": album.spotifyId ?? "", 
            "appleMusicId": album.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        // Use album ID directly instead of JSON string for consistency
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString, 
            user_id: userId.uuidString, 
            item_type: "album", 
            item_id: album.id.uuidString, 
            display_order: 0, 
            created_at: Date().iso8601String, 
            item_metadata: metadataJson, 
            title: album.title,
            artist: album.artist,
            album: album.title,
            review: nil as String?, 
            rating: nil
        )
        try await client.database
            .from("reviews")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }

    func addFavoriteArtist(_ artistName: String) async throws {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        
        // Fetch artist image URL from Spotify
        let imageUrl = await SpotifyService.shared.fetchArtistImageUrl(artistName: artistName)

        // Prepare metadata if image is available
        var metadataJson: String? = nil
        if let url = imageUrl, !url.isEmpty {
            let metadata: [String: Any] = ["artistArtUrl": url]
            let metadataData = try JSONSerialization.data(withJSONObject: metadata)
            metadataJson = String(data: metadataData, encoding: .utf8)
        }
        
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "artist",
            item_id: artistName,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            title: artistName,
            artist: artistName,
            album: nil,
            review: nil as String?,
            rating: nil
        )
        try await client.database
            .from("reviews")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func removeFavoriteSong(_ song: Song) async throws {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        let canonicalSongId = try await getCanonicalSongId(for: song)
        try await client.database.from("reviews").delete().eq("user_id", value: userId.uuidString).eq("item_type", value: "song").eq("item_id", value: canonicalSongId.uuidString).execute()
    }
    
    func removeFavoriteAlbum(_ album: Album) async throws {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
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
    
    func removeFavoriteArtist(_ artistName: String) async throws {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let userId = try await client.auth.session.user.id
        try await client.database.from("reviews").delete().eq("user_id", value: userId.uuidString).eq("item_type", value: "artist").eq("item_id", value: artistName).execute()
    }
    
    func addFavorite(userId: UUID, itemType: String, itemId: UUID) async throws {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        let favorite = UserFavorite(id: UUID(), userId: userId.uuidString, itemType: itemType, itemId: itemId.uuidString, displayOrder: 0, createdAt: Date(), itemMetadata: nil as String?, title: nil as String?, artist: nil as String?, album: nil as String?, review: nil as String?, rating: nil as Double?, user: nil, song: nil)
        try await client.database.from("reviews").insert(favorite).execute()
    }
    
    func removeFavorite(userId: UUID, itemType: String, itemId: UUID) async throws {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        try await client.database.from("reviews").delete().eq("user_id", value: userId.uuidString).eq("item_type", value: itemType).eq("item_id", value: itemId.uuidString).execute()
    }
    
    func fetchFavorites(userId: UUID, itemType: String) async throws -> [UserFavorite] {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        return try await client.database.from("reviews").select().eq("user_id", value: userId.uuidString).eq("item_type", value: itemType).order("display_order", ascending: true).execute().value
    }
    
    // MARK: - Public Profile Methods
    
    /// Fetch another user's favorites for public viewing (no authentication required)
    func fetchUserFavorites(for userID: String) async throws -> [UserFavorite] {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        return try await client.database
            .from("reviews")
            .select("*, user:profiles(*)")
            .eq("user_id", value: userID)
            .order("created_at", ascending: false)
            .execute()
            .value
    }

    /// Get the canonical song ID from the database (finds existing song by title/artist or platform ID)
    func getCanonicalSongId(for song: Song) async throws -> UUID {
        guard let client = client else {
            throw NSError(domain: "MusicService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        // First check by platform IDs
        if let appleMusicId = song.appleMusicId, !appleMusicId.isEmpty {
            let response: [Song] = try await client.database
                .from("songs")
                .select()
                .eq("apple_music_id", value: appleMusicId)
                .limit(1)
                .execute()
                .value
            if let existingSong = response.first {
                return existingSong.id
            }
        }
        
        if let spotifyId = song.spotifyId, !spotifyId.isEmpty {
            let response: [Song] = try await client.database
                .from("songs")
                .select()
                .eq("spotify_id", value: spotifyId)
                .limit(1)
                .execute()
                .value
            if let existingSong = response.first {
                return existingSong.id
            }
        }
        
        // Check by exact UUID
        let response: [Song] = try await client.database
            .from("songs")
            .select()
            .eq("id", value: song.id.uuidString)
            .limit(1)
            .execute()
            .value
        if let existingSong = response.first {
            return existingSong.id
        }
        
        // Check by title and artist
        let existingSongs = try await findExactMatchingSongs(title: song.title, artist: song.artist)
        if let existingSong = existingSongs.first {
            return existingSong.id
        }
        
        // If no existing song found, return the original ID
        return song.id
    }

} 
