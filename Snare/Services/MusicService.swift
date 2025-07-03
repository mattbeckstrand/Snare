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
    
    /// Enhanced song existence check that includes metadata-based matching
    func verifySongExists(song: Song) async throws -> Bool {
        // First check by platform IDs (most reliable)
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
        let exactMatch: [Song] = try await client.database
            .from("songs")
            .select()
            .eq("id", value: song.id.uuidString)
            .limit(1)
            .execute()
            .value
        if !exactMatch.isEmpty { return true }
        
        // ✅ NEW: Check for similar songs by metadata to catch duplicates
        // This helps when the same song comes from different sources with different IDs
        return try await findSimilarSong(song) != nil
    }
    
    /// Find similar song based on metadata matching
    private func findSimilarSong(_ song: Song) async throws -> Song? {
        // Search for songs with similar title and artist
        let similarSongs: [Song] = try await client.database
            .from("songs")
            .select()
            .ilike("title", value: "%\(song.title)%")
            .ilike("artist", value: "%\(song.artist)%")
            .limit(10)
            .execute()
            .value
        
        // Find the best match using fuzzy string matching
        for existingSong in similarSongs {
            if isSimilarSong(song, existingSong) {
                return existingSong
            }
        }
        
        return nil
    }
    
    /// Check if two songs are likely the same song
    private func isSimilarSong(_ song1: Song, _ song2: Song) -> Bool {
        // Normalize strings for comparison
        let title1 = song1.title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let title2 = song2.title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let artist1 = song1.artist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let artist2 = song2.artist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Check for exact title and artist match
        if title1 == title2 && artist1 == artist2 {
            return true
        }
        
        // Check for very similar title and exact artist match
        if artist1 == artist2 && stringSimilarity(title1, title2) > 0.85 {
            return true
        }
        
        return false
    }
    
    /// Calculate string similarity using Levenshtein distance
    private func stringSimilarity(_ str1: String, _ str2: String) -> Double {
        let longer = str1.count > str2.count ? str1 : str2
        let shorter = str1.count > str2.count ? str2 : str1
        
        if longer.isEmpty { return 1.0 }
        
        let editDistance = levenshteinDistance(shorter, longer)
        return Double(longer.count - editDistance) / Double(longer.count)
    }
    
    /// Calculate Levenshtein distance between two strings
    private func levenshteinDistance(_ str1: String, _ str2: String) -> Int {
        let s1 = Array(str1)
        let s2 = Array(str2)
        
        var matrix = Array(repeating: Array(repeating: 0, count: s2.count + 1), count: s1.count + 1)
        
        for i in 0...s1.count { matrix[i][0] = i }
        for j in 0...s2.count { matrix[0][j] = j }
        
        for i in 1...s1.count {
            for j in 1...s2.count {
                let cost = s1[i-1] == s2[j-1] ? 0 : 1
                matrix[i][j] = min(
                    matrix[i-1][j] + 1,
                    matrix[i][j-1] + 1,
                    matrix[i-1][j-1] + cost
                )
            }
        }
        
        return matrix[s1.count][s2.count]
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

    /// Enhanced song storage with better conflict resolution and merging
    func storeSong(_ song: Song) async throws {
        // ✅ NEW: Check if similar song already exists and merge if needed
        if let existingSong = try await findSimilarSong(song) {
            // Merge the songs, preferring the new song's data but keeping platform IDs
            let mergedSong = mergeSongs(existing: existingSong, new: song)
            try await updateExistingSong(mergedSong)
            return
        }
        
        let songMeta = SongMetadata(
            id: song.id,
            title: song.title,
            artist: song.artist,
            album: song.album,
            albumArtUrl: normalizeArtworkUrl(song: song),
            duration: song.duration,
            genre: song.genre,
            releaseDate: song.releaseDate,
            createdAt: song.createdAt,
            spotifyId: song.spotifyId,
            appleMusicId: song.appleMusicId,
            previewUrl: song.previewUrl,
            externalUrls: song.externalUrls
        )
        
        // Simplified conflict resolution - prefer platform IDs over generic ID
        let onConflictKey = if let _ = song.appleMusicId, !song.appleMusicId!.isEmpty {
            "apple_music_id"
        } else if let _ = song.spotifyId, !song.spotifyId!.isEmpty {
            "spotify_id"
        } else {
            "id"
        }
        
        try await client.database
            .from("songs")
            .upsert(songMeta, onConflict: onConflictKey)
            .execute()
    }
    
    /// Merge data from two songs, preferring the best available information
    private func mergeSongs(existing: Song, new: Song) -> Song {
        return Song(
            id: existing.id, // Keep existing ID to maintain review links
            title: new.title.isEmpty ? existing.title : new.title,
            artist: new.artist.isEmpty ? existing.artist : new.artist,
            album: new.album.isEmpty ? existing.album : new.album,
            albumArtUrl: chooseBestArtworkUrl(existing: existing.albumArtUrl, new: new.albumArtUrl),
            duration: new.duration > 0 ? new.duration : existing.duration,
            genre: new.genre ?? existing.genre,
            releaseDate: new.releaseDate ?? existing.releaseDate,
            createdAt: existing.createdAt,
            spotifyId: new.spotifyId ?? existing.spotifyId,
            appleMusicId: new.appleMusicId ?? existing.appleMusicId,
            previewUrl: new.previewUrl ?? existing.previewUrl,
            externalUrls: mergeExternalUrls(existing: existing.externalUrls, new: new.externalUrls),
            playedAt: new.playedAt ?? existing.playedAt
        )
    }
    
    /// Choose the best artwork URL between existing and new
    private func chooseBestArtworkUrl(existing: String, new: String) -> String {
        // Prefer URLs that are cross-user compatible
        if new.hasPrefix("https://") && !new.hasPrefix("musicKit://") {
            return new
        }
        if existing.hasPrefix("https://") && !existing.hasPrefix("musicKit://") {
            return existing
        }
        // Fallback to new if existing is user-specific
        if existing.hasPrefix("musicKit://") {
            return new
        }
        return existing
    }
    
    /// Merge external URLs from two sources
    private func mergeExternalUrls(existing: [String: String]?, new: [String: String]?) -> [String: String]? {
        guard let existing = existing else { return new }
        guard let new = new else { return existing }
        
        var merged = existing
        for (key, value) in new {
            merged[key] = value
        }
        return merged
    }
    
    /// Update an existing song in the database
    private func updateExistingSong(_ song: Song) async throws {
        let songMeta = SongMetadata(
            id: song.id,
            title: song.title,
            artist: song.artist,
            album: song.album,
            albumArtUrl: normalizeArtworkUrl(song: song),
            duration: song.duration,
            genre: song.genre,
            releaseDate: song.releaseDate,
            createdAt: song.createdAt,
            spotifyId: song.spotifyId,
            appleMusicId: song.appleMusicId,
            previewUrl: song.previewUrl,
            externalUrls: song.externalUrls
        )
        
        try await client.database
            .from("songs")
            .update(songMeta)
            .eq("id", value: song.id.uuidString)
            .execute()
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

    /// Enhanced favorite songs retrieval with better song reconstruction
    func getFavoriteSongs() async throws -> [Song] {
        let userId = try await client.auth.session.user.id
        let favorites: [UserFavorite] = try await fetchFavorites(userId: userId, itemType: "song")

        var songs: [Song] = []
        for favorite in favorites {
            // ✅ ENHANCED: Try to get the actual song from database first
            if let songId = UUID(uuidString: favorite.itemId),
               let actualSong = try? await fetchSong(id: songId) {
                // Use the actual song data but preserve any metadata from favorites
                let enhancedSong = enhanceSongWithFavoriteMetadata(song: actualSong, favorite: favorite)
                songs.append(enhancedSong)
                continue
            }
            
            // ✅ FALLBACK: Reconstruct song from favorite metadata if song not found in database
            var albumArtUrl: String = ""
            var title: String = ""
            var artist: String = ""
            var album: String = ""
            var spotifyId: String? = nil
            var appleMusicId: String? = nil
            
            // Extract metadata from JSON if available
            if let metadataString = favorite.itemMetadata,
               let metadataData = metadataString.data(using: .utf8),
               let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] {
                albumArtUrl = metadata["albumArtUrl"] as? String ?? ""
                title = metadata["title"] as? String ?? ""
                artist = metadata["artist"] as? String ?? ""
                album = metadata["album"] as? String ?? ""
                spotifyId = metadata["spotifyId"] as? String
                appleMusicId = metadata["appleMusicId"] as? String
                
                // Clean up empty string IDs
                if spotifyId?.isEmpty == true { spotifyId = nil }
                if appleMusicId?.isEmpty == true { appleMusicId = nil }
            }
            
            // Use favorite fields as fallback
            if title.isEmpty { title = favorite.title ?? "Unknown Song" }
            if artist.isEmpty { artist = favorite.artist ?? "Unknown Artist" }
            if album.isEmpty { album = favorite.album ?? "Unknown Album" }
            
            // Generate appropriate song ID
            let songId = generateStableSongId(
                title: title,
                artist: artist, 
                album: album,
                spotifyId: spotifyId,
                appleMusicId: appleMusicId
            )
            
            let song = Song(
                id: songId,
                title: title,
                artist: artist,
                album: album,
                albumArtUrl: normalizeArtworkUrl(albumArtUrl: albumArtUrl, artist: artist, album: album),
                duration: 0,
                genre: nil as String?,
                releaseDate: nil as Date?,
                createdAt: Date(),
                spotifyId: spotifyId,
                appleMusicId: appleMusicId,
                previewUrl: nil as String?,
                externalUrls: createExternalUrls(spotifyId: spotifyId, appleMusicId: appleMusicId),
                playedAt: nil as Date?
            )
            songs.append(song)
        }
        return songs
    }
    
    /// Enhance a song with metadata from favorites (preserving database data priority)
    private func enhanceSongWithFavoriteMetadata(song: Song, favorite: UserFavorite) -> Song {
        // Keep the original song but potentially enhance artwork if needed
        let enhancedArtworkUrl = song.albumArtUrl.isEmpty ? 
            extractArtworkFromFavorite(favorite) : song.albumArtUrl
            
        return Song(
            id: song.id,
            title: song.title,
            artist: song.artist,
            album: song.album,
            albumArtUrl: normalizeArtworkUrl(albumArtUrl: enhancedArtworkUrl, artist: song.artist, album: song.album),
            duration: song.duration,
            genre: song.genre,
            releaseDate: song.releaseDate,
            createdAt: song.createdAt,
            spotifyId: song.spotifyId,
            appleMusicId: song.appleMusicId,
            previewUrl: song.previewUrl,
            externalUrls: song.externalUrls,
            playedAt: song.playedAt
        )
    }
    
    /// Extract artwork URL from favorite metadata
    private func extractArtworkFromFavorite(_ favorite: UserFavorite) -> String {
        guard let metadataString = favorite.itemMetadata,
              let metadataData = metadataString.data(using: .utf8),
              let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any],
              let artUrl = metadata["albumArtUrl"] as? String else {
            return ""
        }
        return artUrl
    }
    
    /// Generate stable song ID based on available information
    private func generateStableSongId(title: String, artist: String, album: String, spotifyId: String?, appleMusicId: String?) -> UUID {
        let urlNamespace = UUID(uuidString: "6ba7b811-9dad-11d1-80b4-00c04fd430c8")!
        
        // Prefer platform-specific IDs for stability
        if let spotifyId = spotifyId, !spotifyId.isEmpty {
            return UUIDv5.namespaceUUID(namespace: urlNamespace, name: "spotify:\(spotifyId)")
        }
        
        if let appleMusicId = appleMusicId, !appleMusicId.isEmpty {
            return UUIDv5.namespaceUUID(namespace: urlNamespace, name: "applemusic:\(appleMusicId)")
        }
        
        // Fallback to metadata-based ID
        return UUIDv5.namespaceUUID(namespace: urlNamespace, name: "metadata:\(artist):\(title):\(album)")
    }
    
    /// Create external URLs based on available platform IDs
    private func createExternalUrls(spotifyId: String?, appleMusicId: String?) -> [String: String]? {
        var urls: [String: String] = [:]
        
        if let spotifyId = spotifyId, !spotifyId.isEmpty {
            urls["spotify"] = "https://open.spotify.com/track/\(spotifyId)"
        }
        
        if let appleMusicId = appleMusicId, !appleMusicId.isEmpty {
            urls["apple_music"] = "https://music.apple.com/us/song/\(appleMusicId)"
        }
        
        return urls.isEmpty ? nil : urls
    }
    
    /// Enhanced artwork URL normalization
    private func normalizeArtworkUrl(albumArtUrl: String, artist: String, album: String) -> String {
        // If already have a good URL, use it
        if albumArtUrl.hasPrefix("https://") && !albumArtUrl.hasPrefix("musicKit://") {
            return albumArtUrl
        }
        
        // If it's a user-specific URL, return empty to trigger fallback
        if albumArtUrl.hasPrefix("musicKit://") {
            return ""
        }
        
        // Return the original URL (might be empty, which will trigger fallback in UI)
        return albumArtUrl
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
            song_id: song.id.uuidString, 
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

    /// Public method to find existing songs by metadata (used by ProfileViewModel)
    func findExistingSongs(title: String, artist: String) async throws -> [Song] {
        // Search for songs with similar title and artist
        let similarSongs: [Song] = try await client.database
            .from("songs")
            .select()
            .ilike("title", value: "%\(title)%")
            .ilike("artist", value: "%\(artist)%")
            .limit(5)
            .execute()
            .value
        
        // Filter to only very similar matches
        return similarSongs.filter { existingSong in
            let titleMatch = existingSong.title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            let artistMatch = existingSong.artist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            let searchTitle = title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            let searchArtist = artist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            
            return titleMatch == searchTitle && artistMatch == searchArtist
        }
    }

} 
