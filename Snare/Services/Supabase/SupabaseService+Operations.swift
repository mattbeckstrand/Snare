import Foundation

// MARK: - Misc Operations (Song CRUD, Auth, Export, Sync, Notifications)

extension SupabaseService {

    // MARK: - Song Fetch & Cache

    /// Fetch a list of songs by ID with retry + chunking to avoid huge URL queries and reduce time-outs.
    /// - Parameters:
    ///   - ids: Array of song UUID strings (canonical lower-case). Order will be preserved in the returned array.
    ///   - retries: Number of retry attempts per chunk on transient failure.
    /// - Returns: `[Song]` in the same order as the incoming `ids` (where found).
    func fetchSongsByIds(ids: [String], retries: Int = 2) async throws -> [Song] {
        // Separate already-cached IDs from ones we still need.
        var remainingIds = ids.filter { songCache[$0] == nil }
        var fetchedSongs: [Song] = []

        // Chunk the remaining IDs to keep each request URL reasonable (and Supabase happier).
        while !remainingIds.isEmpty {
            let chunk = Array(remainingIds.prefix(songFetchChunkSize))
            remainingIds.removeFirst(min(songFetchChunkSize, remainingIds.count))

            var attempt = 0
            var success = false
            while attempt <= retries && !success {
                do {
                    let songs: [Song] = try await client.database
                        .from("songs")
                        .select()
                        .in("id", values: chunk)
                        .execute()
                        .value

                    // Cache and accumulate.
                    for song in songs { songCache[song.id.uuidString] = song }
                    fetchedSongs.append(contentsOf: songs)
                    success = true
                } catch {
                    attempt += 1
                    if attempt > retries {
                        // Failed to fetch songs chunk after retries
                    } else {
                        // Exponential back-off (0.2s * 2^attempt)
                        let delayNs = UInt64(200_000_000 * Int(pow(2.0, Double(attempt - 1))))
                        try await Task.sleep(nanoseconds: delayNs)
                    }
                }
            }
        }

        // Assemble final list preserving original order where we have songs.
        var ordered: [Song] = []
        for id in ids {
            if let song = songCache[id] {
                ordered.append(song)
            }
        }
        return ordered
    }

    /// Public wrapper to fetch songs by canonical UUIDs while preserving input order
    func fetchSongsByIdsOrdered(_ ids: [UUID]) async throws -> [Song] {
        guard !ids.isEmpty else { return [] }
        let idStrings = ids.map { $0.uuidString }
        return try await fetchSongsByIds(ids: idStrings)
    }

    // MARK: - Song Operations

    func fetchSong(id: UUID) async throws -> Song {
        return try await client.database
            .from("songs")
            .select()
            .eq("id", value: id.uuidString)
            .single()
            .execute()
            .value
    }

    struct FavoriteArtistInsert: Encodable {
        let user_id: String
        let artist: String
    }

    // MARK: - Song Updates

    /// Persist newly discovered ISRC for a song (fire-and-forget).
    func updateSongISRC(id: UUID, isrc: String) async throws {
        _ = try await client.database
            .from("songs")
            .update(["isrc": isrc])
            .eq("id", value: id.uuidString)
            .execute()
    }

    /// Persist newly resolved Apple Music ID for a song (fire-and-forget).
    func updateSongAppleMusicId(id: UUID, appleMusicId: String) async throws {
        _ = try await client.database
            .from("songs")
            .update(["apple_music_id": appleMusicId])
            .eq("id", value: id.uuidString)
            .execute()
    }

    /// Persist newly resolved Spotify ID for a song (fire-and-forget).
    func updateSongSpotifyId(id: UUID, spotifyId: String) async throws {
        _ = try await client.database
            .from("songs")
            .update(["spotify_id": spotifyId])
            .eq("id", value: id.uuidString)
            .execute()
    }

    // MARK: - Auth

    func signOutAsync() async throws {
        let url = URL(string: "\(supabaseUrl)/auth/v1/logout")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")

        let (_, _) = try await URLSession.shared.data(for: request)
        AuthService.shared.session = nil
    }

    // MARK: - Push Notifications

    /// Send push notification via Supabase Edge Function
    func sendPushNotification(
        userId: String,
        title: String,
        body: String,
        type: String,
        data: [String: Any],
        badge: Int
    ) async throws {
        // Convert [String: Any] to [String: String] for Encodable conformance
        let stringData = data.mapValues { String(describing: $0) }

        struct PushNotificationPayload: Encodable {
            let userId: String
            let title: String
            let body: String
            let type: String
            let data: [String: String]
            let badge: Int
        }

        let payload = PushNotificationPayload(
            userId: userId,
            title: title,
            body: body,
            type: type,
            data: stringData,
            badge: badge
        )

        try await client.functions
            .invoke("send-push-notification", options: .init(body: payload))
    }

    /// Send push notification to multiple users
    func sendPushNotificationToUsers(
        userIds: [String],
        title: String,
        body: String,
        type: String = "default",
        data: [String: Any] = [:],
        badge: Int = 1
    ) async throws {
        for userId in userIds {
            try await sendPushNotification(
                userId: userId,
                title: title,
                body: body,
                type: type,
                data: data,
                badge: badge
            )
        }
    }

    // MARK: - User Data Export

    func exportUserData() async throws -> Data {
        guard let user = authService.session?.user else {
            throw DataExportError.notAuthenticated
        }

        // Build REST RPC request to fetch raw JSON
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/export_user_data")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")

        let body: [String: Any] = ["p_user_id": user.id.uuidString]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            return data
        } catch {
            throw DataExportError.exportFailed(error)
        }
    }

    // MARK: - Sync Event Logging

    struct SyncEvent: Codable {
        let id: String
        let user_id: String
        let platform: String
        let status: String // "success", "failed"
        let error_message: String?
        let tracks_processed: Int?
        let timestamp: Date

        init(userId: String, platform: String, status: String, errorMessage: String? = nil, tracksProcessed: Int? = nil) {
            self.id = UUID().uuidString
            self.user_id = userId
            self.platform = platform
            self.status = status
            self.error_message = errorMessage
            self.tracks_processed = tracksProcessed
            self.timestamp = Date()
        }
    }

    /// Log sync events for debugging and monitoring
    func logSyncEvent(platform: String, status: String, errorMessage: String? = nil, tracksProcessed: Int? = nil) async {
        do {
            guard let user = authService.session?.user else { return }

            let event = SyncEvent(
                userId: user.id.uuidString,
                platform: platform,
                status: status,
                errorMessage: errorMessage,
                tracksProcessed: tracksProcessed
            )

            try await client.database
                .from("sync_events")
                .insert(event)
                .execute()
        } catch {
            // Silent fail for logging - we don't want logging errors to break sync

        }
    }
}
