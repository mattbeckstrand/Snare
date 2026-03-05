import Foundation

// MARK: - Batch Last Listen
extension SupabaseService {
    struct LastListenRow: Decodable { let user_id: UUID; let last_listen_at: Date? }

    /// Fetch last listen timestamps for a batch of users using the SQL RPC `batch_last_listen_at`.
    /// - Parameters:
    ///   - userIds: UUIDs to query
    ///   - since: Optional lower bound to filter recent plays
    /// - Returns: Map of userId -> last_listen_at
    func fetchLastListenAtForUsers(userIds: [UUID], since: Date? = nil) async -> [UUID: Date] {
        guard !userIds.isEmpty else { return [:] }
        do {
            struct Params: Encodable { let p_user_ids: [UUID]; let p_since: Date? }
            let params = Params(p_user_ids: userIds, p_since: since)
            let rows: [LastListenRow] = try await client
                .rpc("batch_last_listen_at", params: params)
                .execute()
                .value
            var result: [UUID: Date] = [:]
            for row in rows {
                if let ts = row.last_listen_at { result[row.user_id] = ts }
            }
            #if DEBUG
            print(String(format: "[SupabaseService] batch_last_listen_at users=%d hits=%d", userIds.count, result.count))
            #endif
            return result
        } catch {
            #if DEBUG
            print("[SupabaseService][Error] batch_last_listen_at failed: \(error)")
            #endif
            return [:]
        }
    }
}

// MARK: - Song Ratings
extension SupabaseService {
    /// Upsert a song rating for the current user and song.
    /// - Parameters:
    ///   - rating: The rating payload
    ///   - addedToLibrary: When true, mark this rating event as resulting from an Add-to-Library action
    func saveSongRating(_ rating: SongRating, addedToLibrary: Bool = false) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        // Prepare unified reel_events payload (rating as an event)
        struct RatingEventInsert: Encodable {
            let user_id: String
            let song_id: String
            let event_type: String
            let started_at: Date?
            let ended_at: Date?
            let dwell_seconds: Double?
            let pct_watched: Double?
            let session_id: String?
            let position_in_session: Int?
            let context: [String: AnyEncodable]
            let rating: String?
            let added_to_library: Bool
        }
        let payload = RatingEventInsert(
            user_id: user.id.uuidString,
            song_id: rating.songId.uuidString,
            event_type: rating.rating.rawValue, // 'thumbs_up' | 'thumbs_down' | 'neutral'
            started_at: rating.timestamp,
            ended_at: rating.timestamp,
            dwell_seconds: rating.context.listenDuration,
            pct_watched: nil,
            session_id: rating.context.sessionId,
            position_in_session: nil,
            context: [
                "timeOfDay": AnyEncodable(rating.context.timeOfDay),
                "dayOfWeek": AnyEncodable(rating.context.dayOfWeek),
                "sessionId": AnyEncodable(rating.context.sessionId),
                "previousRating": AnyEncodable(rating.context.previousRating?.rawValue ?? "null"),
                "listenDuration": AnyEncodable(rating.context.listenDuration ?? 0),
                "source": AnyEncodable(rating.context.source)
            ],
            rating: rating.rating.rawValue,
            added_to_library: addedToLibrary
        )
        // Insert with basic retry for transient failures
        var attempt = 0
        var lastError: Error?
        while attempt < 2 {
            do {
                try await client.database
                    .from("reel_events")
                    .insert(payload)
                    .execute()
                lastError = nil
                break
            } catch {
                lastError = error
                attempt += 1
                if attempt < 2 {
                    // brief backoff ~150ms
                    try? await Task.sleep(nanoseconds: 150_000_000)
                }
            }
        }
        if let err = lastError { throw err }
    }
}
