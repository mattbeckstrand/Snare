import Foundation
import Supabase

@MainActor
class MusicService {
    static let shared = MusicService()

    private let client: SupabaseClient

    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
    }

    // MARK: - Song Operations
    
    /// Verifies if a song exists in the database by its unique identifier (apple_music_id, spotify_id, or id)
    func verifySongExists(song: Song) async throws -> Bool {
        if let appleMusicId = song.appleMusicId, !appleMusicId.isEmpty {
            let response: [Song] = try await client.database
                .from("songs")
                .select()
                .eq("apple_music_id", value: appleMusicId)
                .limit(1)
                .execute()
                .value
            return !response.isEmpty
        } else if let spotifyId = song.spotifyId, !spotifyId.isEmpty {
            let response: [Song] = try await client.database
                .from("songs")
                .select()
                .eq("spotify_id", value: spotifyId)
                .limit(1)
                .execute()
                .value
            return !response.isEmpty
        } else {
            let response: [Song] = try await client.database
                .from("songs")
                .select()
                .eq("id", value: song.id.uuidString)
                .limit(1)
                .execute()
                .value
            return !response.isEmpty
        }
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
        }
    }

    /// Upserts a song using the correct unique identifier and verifies storage
    func storeSong(_ song: Song) async throws {
        do {
            // Normalize artwork URL to be cross-user compatible
            var normalizedArtworkUrl = normalizeArtworkUrl(song: song)
            
            // If normalization produced an empty URL (e.g. user-specific Apple Music artwork),
            // try a lightweight Apple iTunes Search lookup to obtain a public CDN image.
            if normalizedArtworkUrl.isEmpty {
                if let itunesUrl = await fetchItunesArtworkUrl(artist: song.artist, album: song.album), !itunesUrl.isEmpty {
                    print("✅ [MusicService] Found public artwork via iTunes Search for \(song.album) – using that instead")
                    normalizedArtworkUrl = itunesUrl
                }
            }
            
            let songMeta = SongMetadata(
                id: song.id,
                title: song.title,
                artist: song.artist,
                album: song.album,
                albumArtUrl: normalizedArtworkUrl,
                duration: song.duration,
                genre: song.genre,
                releaseDate: song.releaseDate,
                createdAt: song.createdAt,
                spotifyId: song.spotifyId,
                appleMusicId: song.appleMusicId,
                previewUrl: song.previewUrl,
                externalUrls: song.externalUrls
            )
            
            var onConflictKey = "id"
            if let appleMusicId = song.appleMusicId, !appleMusicId.isEmpty {
                onConflictKey = "apple_music_id"
            } else if let spotifyId = song.spotifyId, !spotifyId.isEmpty {
                onConflictKey = "spotify_id"
            }
            _ = try await client.database
                .from("songs")
                .upsert(songMeta, onConflict: onConflictKey)
                .select()
                .single()
                .execute()
            
            try? await Task.sleep(nanoseconds: 300_000_000)
            let exists = try await verifySongExists(song: song)
            if !exists {
                throw NSError(domain: "MusicService", code: 404, userInfo: [NSLocalizedDescriptionKey: "Failed to verify song after storage"])
            }
        } catch {
            throw error
        }
    }
    
    /// Normalize artwork URLs to be cross-user compatible
    private func normalizeArtworkUrl(song: Song) -> String {
        // If we have a Spotify ID, prefer Spotify for artwork (more reliable cross-user)
        if let spotifyId = song.spotifyId, !spotifyId.isEmpty {
            // Keep existing URL if it's already a public Spotify CDN URL
            if song.albumArtUrl.hasPrefix("https://i.scdn.co/image/") {
                return song.albumArtUrl
            }
            // For non-public URLs, we could fetch via Spotify Web API
            // This would require an async call, so for now return original and let UI handle fallback
            return song.albumArtUrl
        }
        
        // If we have an Apple Music ID, check if we need to normalize the URL
        if let appleMusicId = song.appleMusicId, !appleMusicId.isEmpty {
            // If it's a user-specific library URL, we need to normalize it
            if song.albumArtUrl.hasPrefix("musicKit://") {
                // User-specific URLs won't work cross-user, return empty to trigger fallback
                print("🔄 Normalizing user-specific Apple Music URL for song: \(song.title)")
                return ""
            }
            // If it's already a public Apple Music CDN URL, keep it
            if song.albumArtUrl.hasPrefix("https://is") && song.albumArtUrl.contains("mzstatic.com") {
                return song.albumArtUrl
            }
        }
        
        // For any other cases, return the original URL
        return song.albumArtUrl
    }
    
    /// Lightweight Apple iTunes Search lookup for album artwork (public, no auth required)
    private func fetchItunesArtworkUrl(artist: String, album: String) async -> String? {
        let query = "\(artist) \(album)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty,
              let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        let urlString = "https://itunes.apple.com/search?term=\(encoded)&media=music&entity=album&limit=1"
        guard let url = URL(string: urlString) else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let results = json["results"] as? [[String: Any]],
               let first = results.first,
               let art100 = first["artworkUrl100"] as? String {
                // Upgrade to 300x300 resolution
                return art100.replacingOccurrences(of: "100x100bb.jpg", with: "300x300bb.jpg")
            }
        } catch {
            print("⚠️ [MusicService] iTunes Search artwork lookup failed – \(error.localizedDescription)")
        }
        return nil
    }
    
    func getRecentSongs(limit: Int = 50) async throws -> [Song] {
        guard let userId = (try? await client.auth.session.user.id.uuidString) else { return [] }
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
        return try await client.database.from("songs").select().ilike("artist", value: "%\(artist)%").execute().value
    }
    
    func getSongsByAlbum(_ album: String) async throws -> [Song] {
        return try await client.database.from("songs").select().ilike("album", value: "%\(album)%").execute().value
    }

    func fetchSong(id: UUID) async throws -> Song {
        return try await client.database.from("songs").select().eq("id", value: id.uuidString).single().execute().value
    }

    // MARK: - Favorites Operations

    func getFavoriteSongs() async throws -> [Song] {
        let userId = try await client.auth.session.user.id
        let favorites: [UserFavorite] = try await fetchFavorites(userId: userId, itemType: "song")

        var songs: [Song] = []
        for favorite in favorites {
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
            if title.isEmpty { title = favorite.title ?? "" }
            if artist.isEmpty { artist = favorite.artist ?? "" }
            if album.isEmpty { album = favorite.album ?? "" }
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
                playedAt: nil as Date?
            )
            songs.append(song)
        }
        return songs
    }
    
    func getFavoriteAlbums() async throws -> [Album] {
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
    
    func getFavoriteArtists(for userId: UUID) async throws -> [String] {
        let favorites: [UserFavorite] = try await fetchFavorites(userId: userId, itemType: "artist")
        return favorites.map { $0.itemId }
    }

    func addFavoriteSong(_ song: Song) async throws {
        let userId = try await client.auth.session.user.id
        
        // Store the song in the songs table using the proper storeSong method
        try await storeSong(song)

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
            item_id: song.id.uuidString, 
            display_order: 0, 
            created_at: Date().iso8601String, 
            item_metadata: metadataJson, 
            title: song.title,           // ✅ Add title
            artist: song.artist,         // ✅ Add artist  
            album: song.album,           // ✅ Add album
            review: nil as String?, 
            rating: nil as Int?
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func addFavoriteAlbum(_ album: Album) async throws {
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
            rating: nil as Int?
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func addFavoriteArtist(_ artistName: String) async throws {
        let userId = try await client.auth.session.user.id
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "artist",
            item_id: artistName,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: nil as String?,
            title: artistName,
            artist: artistName,
            album: nil,
            review: nil as String?,
            rating: nil as Int?
        )

        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func removeFavoriteSong(_ song: Song) async throws {
        let userId = try await client.auth.session.user.id
        try await client.database.from("user_favorites").delete().eq("user_id", value: userId.uuidString).eq("item_type", value: "song").eq("item_id", value: song.id.uuidString).execute()
    }
    
    func removeFavoriteAlbum(_ album: Album) async throws {
        let userId = try await client.auth.session.user.id
        try await client.database
            .from("user_favorites")
            .delete()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "album")
            .eq("item_id", value: album.id.uuidString)
            .execute()
    }
    
    func removeFavoriteArtist(_ artist: String) async throws {
        let userId = try await client.auth.session.user.id
        try await client.database.from("user_favorites").delete().eq("user_id", value: userId.uuidString).eq("item_type", value: "artist").eq("item_id", value: artist).execute()
    }
    
    func addFavorite(userId: UUID, itemType: String, itemId: UUID) async throws {
        let favorite = UserFavorite(id: UUID().uuidString, userId: userId.uuidString, itemType: itemType, itemId: itemId.uuidString, displayOrder: 0, createdAt: Date(), itemMetadata: nil as String?, title: nil as String?, artist: nil as String?, album: nil as String?, review: nil as String?, rating: nil as Int?)
        try await client.database.from("user_favorites").insert(favorite).execute()
    }
    
    func removeFavorite(userId: UUID, itemType: String, itemId: UUID) async throws {
        try await client.database.from("user_favorites").delete().eq("user_id", value: userId.uuidString).eq("item_type", value: itemType).eq("item_id", value: itemId.uuidString).execute()
    }
    
    func fetchFavorites(userId: UUID, itemType: String) async throws -> [UserFavorite] {
        return try await client.database.from("user_favorites").select().eq("user_id", value: userId.uuidString).eq("item_type", value: itemType).order("display_order", ascending: true).execute().value
    }
    
    // MARK: - Public Profile Methods
    
    /// Fetch another user's favorites for public viewing (no authentication required)
    func fetchUserFavorites(for userID: String) async throws -> [UserFavorite] {
        return try await client.database
            .from("user_favorites")
            .select("*, user:profiles(*)")
            .eq("user_id", value: userID)
            .order("created_at", ascending: false)
            .execute()
            .value
    }

} 