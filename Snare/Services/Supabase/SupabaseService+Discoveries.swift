import Foundation

// MARK: - Discoveries & Sharing

extension SupabaseService {

    // MARK: - Promote to Share

    /// Promote a song from routine listening to intentional sharing
    func promoteToShare(song: Song, shareType: ShareType, shareMessage: String?) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }

        let userId = user.id
        let musicService = MusicService.shared

        // First, ensure the song is stored in the database
        try await musicService.storeSong(song)

        // Get the canonical song ID from the database
        let canonicalSongId = try await musicService.getCanonicalSongId(for: song)

        // Fetch existing review for this user/song
        let existing: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "song")
            .eq("item_id", value: canonicalSongId.uuidString)
            .limit(1)
            .execute()
            .value
        let reviewId: String
        if let existingReview = existing.first {
            reviewId = existingReview.id.uuidString
        } else {
            reviewId = UUID().uuidString
        }

        // Prepare metadata for the share
        let metadata: [String: Any] = [
            "share_type": shareType.rawValue,
            "share_message": shareMessage ?? "",
            "is_promoted": true,
            "title": song.title,
            "artist": song.artist,
            "album": song.album,
            "albumArtUrl": song.albumArtUrl,
            "spotifyId": song.spotifyId ?? "",
            "appleMusicId": song.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)

        // Create a share record in the reviews table
        let shareRecord = UserFavoriteInsert(
            id: reviewId,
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
            review: shareMessage,
            rating: nil
        )

        // Use upsert to prevent duplicates
        try await client.database
            .from("reviews")
            .upsert(shareRecord, onConflict: "user_id,item_type,item_id")
            .execute()
    }

    /// Share an album to friends
    func promoteAlbumToShare(album: Album, shareType: ShareType, shareMessage: String?) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }

        let userId = user.id

        // Fetch existing review for this user/album
        let existing: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "album")
            .eq("item_id", value: album.id.uuidString)
            .limit(1)
            .execute()
            .value
        let reviewId: String
        if let existingReview = existing.first {
            reviewId = existingReview.id.uuidString
        } else {
            reviewId = UUID().uuidString
        }

        // Prepare metadata for the share
        let metadata: [String: Any] = [
            "share_type": shareType.rawValue,
            "share_message": shareMessage ?? "",
            "is_promoted": true,
            "title": album.title,
            "artist": album.artist,
            "artworkUrl": album.artworkUrl,
            "spotifyId": album.spotifyId ?? "",
            "appleMusicId": album.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)

        // Create a share record in the reviews table
        let shareRecord = UserFavoriteInsert(
            id: reviewId,
            user_id: userId.uuidString,
            item_type: "album",
            item_id: album.id.uuidString,
            song_id: nil,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            title: album.title,
            artist: album.artist,
            album: album.title,
            review: shareMessage,
            rating: nil
        )

        // Use upsert to prevent duplicates
        try await client.database
            .from("reviews")
            .upsert(shareRecord, onConflict: "user_id,item_type,item_id")
            .execute()
    }

    /// Share an artist to friends
    func promoteArtistToShare(artist: String, shareType: ShareType, shareMessage: String?) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }

        let userId = user.id

        // Fetch existing review for this user/artist
        let existing: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "artist")
            .eq("item_id", value: artist)
            .limit(1)
            .execute()
            .value
        let reviewId: String
        if let existingReview = existing.first {
            reviewId = existingReview.id.uuidString
        } else {
            reviewId = UUID().uuidString
        }

        // Prepare metadata for the share
        let metadata: [String: Any] = [
            "share_type": shareType.rawValue,
            "share_message": shareMessage ?? "",
            "is_promoted": true,
            "artist": artist
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)

        // Create a share record in the reviews table
        let shareRecord = UserFavoriteInsert(
            id: reviewId,
            user_id: userId.uuidString,
            item_type: "artist",
            item_id: artist,
            song_id: nil,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            title: artist,
            artist: artist,
            album: nil,
            review: shareMessage,
            rating: nil
        )

        // Use upsert to prevent duplicates
        try await client.database
            .from("reviews")
            .upsert(shareRecord, onConflict: "user_id,item_type,item_id")
            .execute()
    }

    // MARK: - Discovery Shares

    /// Create discovery share for homepage feed only
    func createDiscoveryShare(song: Song, shareMessage: String?) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }

        let userId = user.id
        let musicService = MusicService.shared

        // First, ensure the song is stored in the database
        try await musicService.storeSong(song)

        // Get the canonical song ID from the database
        let canonicalSongId = try await musicService.getCanonicalSongId(for: song)

        // Prepare metadata for the discovery share
        let metadata: [String: Any] = [
            "share_type": "discovery",
            "share_message": shareMessage ?? "",
            "is_promoted": true,
            "title": song.title,
            "artist": song.artist,
            "album": song.album,
            "albumArtUrl": song.albumArtUrl,
            "spotifyId": song.spotifyId ?? "",
            "appleMusicId": song.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)

        // Create a discovery share record in the reviews table
        let discoveryRecord = UserFavoriteInsert(
            id: UUID().uuidString,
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
            review: shareMessage,
            rating: nil
        )

        // Insert the discovery share (no upsert to allow multiple discoveries of the same song)
        try await client.database
            .from("reviews")
            .insert(discoveryRecord)
            .execute()
    }

    /// Create album discovery share
    func createAlbumDiscoveryShare(album: Album, shareMessage: String?) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }

        let userId = user.id

        // Prepare metadata for the discovery share
        let metadata: [String: Any] = [
            "share_type": "discovery",
            "share_message": shareMessage ?? "",
            "is_promoted": true,
            "title": album.title,
            "artist": album.artist,
            "artworkUrl": album.artworkUrl,
            "spotifyId": album.spotifyId ?? "",
            "appleMusicId": album.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)

        // Create a discovery share record in the reviews table
        let discoveryRecord = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "album",
            item_id: album.id.uuidString,
            song_id: nil,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            title: album.title,
            artist: album.artist,
            album: album.title,
            review: shareMessage,
            rating: nil
        )

        // Insert the discovery share
        try await client.database
            .from("reviews")
            .insert(discoveryRecord)
            .execute()
    }

    /// Create artist discovery share
    func createArtistDiscoveryShare(artist: String, shareMessage: String?) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }

        let userId = user.id

        // Prepare metadata for the discovery share
        let metadata: [String: Any] = [
            "share_type": "discovery",
            "share_message": shareMessage ?? "",
            "is_promoted": true,
            "artist": artist
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)

        // Create a discovery share record in the reviews table
        let discoveryRecord = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "artist",
            item_id: artist,
            song_id: nil,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            title: artist,
            artist: artist,
            album: nil,
            review: shareMessage,
            rating: nil
        )

        // Insert the discovery share
        try await client.database
            .from("reviews")
            .insert(discoveryRecord)
            .execute()
    }

    // MARK: - Playlist Posts

    /// Create a playlist post in the reviews table for the feed
    func createPlaylistPost(_ playlist: Playlist) async throws {
        // Ensure authenticated
        guard let user = authService.session?.user else {
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }

        // Build metadata for playlist card rendering
        var metadata: [String: Any] = [
            "share_type": "playlist",
            "title": playlist.name,
            "artist": playlist.owner ?? "",
            "platform": playlist.platform,
            "trackCount": playlist.trackCount,
            "playlistId": playlist.id,
            "platformId": playlist.platformId
        ]
        if let artwork = playlist.artworkUrl { metadata["artworkUrl"] = artwork }

        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)

        // Insert as a review row with item_type = "playlist"
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: user.id.uuidString,
            item_type: "playlist",
            item_id: playlist.id,
            song_id: nil,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            title: playlist.name,
            artist: playlist.owner,
            album: nil,
            review: nil,
            rating: nil
        )

        try await client.database
            .from("reviews")
            .insert(favorite)
            .execute()
    }
}
