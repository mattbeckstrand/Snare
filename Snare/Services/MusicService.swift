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
                releaseDate: nil,
                createdAt: Date(),
                spotifyId: nil,
                appleMusicId: nil,
                previewUrl: nil,
                externalUrls: nil,
                playedAt: nil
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
            let id = UUID()
            let album = Album(
                id: id,
                title: title,
                artist: artist,
                artworkUrl: artworkUrl,
                releaseDate: nil,
                totalTracks: nil,
                genres: nil,
                createdAt: Date(),
                appleMusicId: nil,
                spotifyId: nil,
                previewUrl: nil,
                externalUrls: nil
            )
            albums.append(album)
        }
        return albums
    }
    
    func getFavoriteArtists(for userId: UUID) async throws -> [String] {
        let favorites: [UserFavorite] = try await fetchFavorites(userId: userId, itemType: "artist")
        return favorites.map { $0.itemId }
    }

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

    func addFavoriteSong(_ song: Song) async throws {
        let userId = try await client.auth.session.user.id
        let songQuery = client.database
            .from("songs")
            .select("id")
            .eq("id", value: song.id.uuidString)
        let existingSongs: [Song] = try await songQuery.execute().value

        if existingSongs.isEmpty {
            try await client.database.from("songs").insert(song).execute()
        }

        let metadata: [String: Any] = ["title": song.title, "artist": song.artist, "album": song.album, "albumArtUrl": song.albumArtUrl, "spotifyId": song.spotifyId ?? "", "appleMusicId": song.appleMusicId ?? ""]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)

        let favorite = UserFavoriteInsert(id: UUID().uuidString, user_id: userId.uuidString, item_type: "song", item_id: song.id.uuidString, display_order: 0, created_at: Date().iso8601String, item_metadata: metadataJson, review: nil, rating: nil)
        try await client.database.from("user_favorites").insert(favorite).execute()
    }
    
    func addFavoriteAlbum(_ album: Album) async throws {
        let userId = try await client.auth.session.user.id
        let metadata: [String: Any] = ["title": album.title, "artist": album.artist, "artworkUrl": album.artworkUrl, "spotifyId": album.spotifyId ?? "", "appleMusicId": album.appleMusicId ?? ""]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        let albumData: [String: Any] = ["title": album.title, "artist": album.artist, "artworkUrl": album.artworkUrl, "releaseDate": album.releaseDate?.iso8601String ?? "", "genre": album.genres?.first ?? "", "trackCount": album.totalTracks ?? 0]
        let jsonData = try JSONSerialization.data(withJSONObject: albumData)
        let jsonString = String(data: jsonData, encoding: .utf8)
        let favorite = UserFavoriteInsert(id: UUID().uuidString, user_id: userId.uuidString, item_type: "album", item_id: jsonString ?? "", display_order: 0, created_at: Date().iso8601String, item_metadata: metadataJson, review: nil, rating: nil)
        try await client.database.from("user_favorites").insert(favorite).execute()
    }
    
    func addFavoriteArtist(_ artistName: String) async throws {
        let userId = try await client.auth.session.user.id
        let favorite = UserFavoriteInsert(id: UUID().uuidString, user_id: userId.uuidString, item_type: "artist", item_id: artistName, display_order: 0, created_at: Date().iso8601String, item_metadata: nil, review: nil, rating: nil)
        try await client.database.from("user_favorites").insert(favorite).execute()
    }
    
    func removeFavoriteSong(_ song: Song) async throws {
        let userId = try await client.auth.session.user.id
        try await client.database.from("user_favorites").delete().eq("user_id", value: userId.uuidString).eq("item_type", value: "song").eq("item_id", value: song.id.uuidString).execute()
    }
    
    func removeFavoriteAlbum(_ album: Album) async throws {
        let userId = try await client.auth.session.user.id
        let albumData: [String: Any] = ["title": album.title, "artist": album.artist, "artworkUrl": album.artworkUrl]
        guard let jsonData = try? JSONSerialization.data(withJSONObject: albumData), let jsonString = String(data: jsonData, encoding: .utf8) else {
            throw NSError(domain: "MusicService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Failed to serialize album data"])
        }
        try await client.database.from("user_favorites").delete().eq("user_id", value: userId.uuidString).eq("item_type", value: "album").eq("item_id", value: jsonString).execute()
    }
    
    func removeFavoriteArtist(_ artist: String) async throws {
        let userId = try await client.auth.session.user.id
        try await client.database.from("user_favorites").delete().eq("user_id", value: userId.uuidString).eq("item_type", value: "artist").eq("item_id", value: artist).execute()
    }
    
    func addFavorite(userId: UUID, itemType: String, itemId: UUID) async throws {
        let favorite = UserFavorite(id: UUID().uuidString, userId: userId.uuidString, itemType: itemType, itemId: itemId.uuidString, displayOrder: 0, createdAt: Date(), itemMetadata: nil, title: nil, artist: nil, album: nil, review: nil)
        try await client.database.from("user_favorites").insert(favorite).execute()
    }
    
    func removeFavorite(userId: UUID, itemType: String, itemId: UUID) async throws {
        try await client.database.from("user_favorites").delete().eq("user_id", value: userId.uuidString).eq("item_type", value: itemType).eq("item_id", value: itemId.uuidString).execute()
    }
    
    func fetchFavorites(userId: UUID, itemType: String) async throws -> [UserFavorite] {
        return try await client.database.from("user_favorites").select().eq("user_id", value: userId.uuidString).eq("item_type", value: itemType).order("display_order", ascending: true).execute().value
    }

    // MARK: - Listening Stats
    
    private struct TopItemsParams: Encodable {
        let p_user_id: String
        let p_limit: Int
        let p_since: String?
    }
    
    func getTopSongs(userId: String, since: Date? = nil, limit: Int = 10) async throws -> [SongWithPlays] {
        let params = TopItemsParams(
            p_user_id: userId,
            p_limit: limit,
            p_since: since.map { ISO8601DateFormatter().string(from: $0) }
        )
        return try await client.rpc("get_top_songs", params: params).execute().value
    }

    func getTopAlbums(userId: String, since: Date? = nil, limit: Int = 10) async throws -> [AlbumWithPlays] {
        let params = TopItemsParams(
            p_user_id: userId,
            p_limit: limit,
            p_since: since.map { ISO8601DateFormatter().string(from: $0) }
        )
        return try await client.rpc("get_top_albums", params: params).execute().value
    }

    func getTopArtists(userId: String, since: Date? = nil, limit: Int = 10) async throws -> [ArtistWithPlays] {
        let params = TopItemsParams(
            p_user_id: userId,
            p_limit: limit,
            p_since: since.map { ISO8601DateFormatter().string(from: $0) }
        )
        return try await client.rpc("get_top_artists", params: params).execute().value
    }
} 