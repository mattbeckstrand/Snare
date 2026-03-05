import Foundation

// MARK: - Recommendations & Reel Events

extension SupabaseService {

    // MARK: - Curated Onboarding Albums

    struct CuratedOnboardingAlbumRow: Decodable {
        let title: String
        let artist: String
        let spotify_id: String
        let apple_music_id: String?
        let display_order: Int
        let active: Bool
    }

    /// Fetch curated onboarding Spotify album IDs ordered by display_order, active rows only
    func fetchCuratedOnboardingSpotifyIds() async -> [String] {
        do {
            let rows: [CuratedOnboardingAlbumRow] = try await client.database
                .from("curated_onboarding_albums")
                .select("title,artist,spotify_id,apple_music_id,display_order,active")
                .eq("active", value: true)
                .order("display_order", ascending: true)
                .order("created_at", ascending: true)
                .execute()
                .value
            let ids = rows.map { $0.spotify_id }.filter { !$0.isEmpty }
            return ids
        } catch {
            return []
        }
    }

    private struct UserRecommendationRow: Decodable {
        let song_id: String
    }

    private struct ReelEventInsert: Encodable {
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

    /// Fetch ranked song recommendations for the current user from user_recommendations, preserving order by score.
    func fetchUserRecommendations(limit: Int = 20) async throws -> [Song] {
        guard let userId = authService.session?.user.id.uuidString else { return [] }
        // 1) If feature flag is on, try RPC for similar-taste recs (server-computed SQL on demand)
        if PerformanceFeatures.enableSimilarTasteRecommendations {
            do {
                // Prefer artist-neighbor recs for denser signal
                let artistNeighbor = try await fetchArtistNeighborRecommendations(limit: limit)
                if !artistNeighbor.isEmpty { return artistNeighbor }
                let recs = try await fetchSimilarTasteRecommendations(limit: limit)
                if !recs.isEmpty { return recs }
            } catch {
                // fall back below
            }
        }

        // 2) Fallback: read from materialized table user_recommendations (if populated)
        let rows: [UserRecommendationRow] = try await client.database
            .from("user_recommendations")
            .select("song_id")
            .eq("user_id", value: userId)
            .order("score", ascending: false)
            .limit(limit)
            .execute()
            .value
        let ids: [UUID] = rows.compactMap { UUID(uuidString: $0.song_id) }
        if ids.isEmpty { return [] }
        return try await fetchSongsByIdsOrdered(ids)
    }

    /// Call Supabase RPC that implements similar-taste recommendations (cosine-like overlap), excluding songs already listened to by the current user.
    /// Expected RPC: `get_similar_taste_recs(uid uuid, lookback_days int, rec_limit int)` returning rows with `song_id` ordered by score/recency.
    func fetchSimilarTasteRecommendations(limit: Int = 20, lookbackDays: Int = 60) async throws -> [Song] {
        guard let userId = authService.session?.user.id.uuidString else { return [] }
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_similar_taste_recs")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization"
        )
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let body: [String: Any] = [
            "uid": userId,
            "lookback_days": lookbackDays,
            "rec_limit": limit
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        struct Row: Decodable { let song_id: String }
        let (data, _) = try await URLSession.shared.data(for: request)
        let rows = try JSONDecoder().decode([Row].self, from: data)
        let ids = rows.compactMap { UUID(uuidString: $0.song_id) }
        if ids.isEmpty { return [] }
        return try await fetchSongsByIdsOrdered(ids)
    }

    /// Prefer artist-level neighbor recs for stronger signal.
    func fetchArtistNeighborRecommendations(limit: Int = 20, lookbackDays: Int = 90, k: Int = 30, artistCap: Int = 3) async throws -> [Song] {
        guard let userId = authService.session?.user.id.uuidString else { return [] }
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_artist_neighbor_recs")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let body: [String: Any] = [
            "uid": userId,
            "lookback_days": lookbackDays,
            "k_neighbors": k,
            "rec_limit": limit,
            "artist_cap": artistCap
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        struct Row: Decodable { let song_id: String }
        let (data, _) = try await URLSession.shared.data(for: request)
        let rows = try JSONDecoder().decode([Row].self, from: data)
        let ids = rows.compactMap { UUID(uuidString: $0.song_id) }
        if ids.isEmpty { return [] }
        return try await fetchSongsByIdsOrdered(ids)
    }

    /// Log the start of a reels impression for a song.
    func logReelImpressionStart(songId: UUID,
                                sessionId: UUID,
                                positionInSession: Int,
                                context extra: [String: Encodable] = [:]) async {
        guard let userId = authService.session?.user.id.uuidString else { return }
        let payload = ReelEventInsert(
            user_id: userId,
            song_id: songId.uuidString,
            event_type: "impression_start",
            started_at: Date(),
            ended_at: nil,
            dwell_seconds: nil,
            pct_watched: nil,
            session_id: sessionId.uuidString,
            position_in_session: positionInSession,
            context: extra.mapValues(AnyEncodable.init),
            rating: nil,
            added_to_library: false
        )
        do {
            try await client.database
                .from("reel_events")
                .insert(payload)
                .execute()
        } catch {
            #if DEBUG
            print("[SupabaseService] logReelImpressionStart insert failed: \(error)")
            #endif
        }
    }

    /// Log the end of a reels impression with dwell time and preview completion ratio.
    func logReelImpressionEnd(songId: UUID,
                              sessionId: UUID,
                              positionInSession: Int,
                              startedAt: Date,
                              endedAt: Date = Date(),
                              dwellSeconds: Double?,
                              pctWatched: Double?,
                              rating: String?,
                              addedToLibrary: Bool,
                              context extra: [String: Encodable] = [:]) async {
        guard let userId = authService.session?.user.id.uuidString else { return }
        let payload = ReelEventInsert(
            user_id: userId,
            song_id: songId.uuidString,
            event_type: "impression_end",
            started_at: startedAt,
            ended_at: endedAt,
            dwell_seconds: dwellSeconds,
            pct_watched: pctWatched,
            session_id: sessionId.uuidString,
            position_in_session: positionInSession,
            context: extra.mapValues(AnyEncodable.init),
            rating: rating,
            added_to_library: addedToLibrary
        )
        do {
            try await client.database
                .from("reel_events")
                .insert(payload)
                .execute()
        } catch {
            #if DEBUG
            print("[SupabaseService] logReelImpressionEnd insert failed: \(error)")
            #endif
        }
    }

    /// Deprecated: We now record add-to-library as a thumbs_up rating with added_to_library=true
    func logReelAddedToLibrary(songId: UUID,
                               sessionId: UUID,
                               positionInSession: Int,
                               context extra: [String: Encodable] = [:]) async throws {
        // Intentionally no-op to avoid duplicate rows
    }
}
