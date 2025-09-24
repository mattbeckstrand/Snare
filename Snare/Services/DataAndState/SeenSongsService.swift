import Foundation

@MainActor
final class SeenSongsService: ObservableObject {
    static let shared = SeenSongsService()
    private let supabase = SupabaseService.shared
    
    private init() {}
    
    struct SeenSongInsert: Encodable {
        let user_id: String
        let song_uuid: String
        let context: String?
    }
    
    func markSongAsSeen(songId: UUID, context: String = "reels") async {
        guard let userId = try? await supabase.client.auth.user().id.uuidString else { return }
        let payload = SeenSongInsert(user_id: userId, song_uuid: songId.uuidString.lowercased(), context: context)
        do {
            try await supabase.client.database
                .from("user_seen_songs")
                .upsert(payload, onConflict: "user_id,song_uuid")
                .execute()
        } catch {
            // Best-effort; ignore failures
        }
    }
    
    func fetchSeenSongIds(limit: Int = 2000) async -> Set<UUID> {
        guard let userId = try? await supabase.client.auth.user().id.uuidString else { return [] }
        do {
            struct Row: Decodable { let song_uuid: String }
            let rows: [Row] = try await supabase.client.database
                .from("user_seen_songs")
                .select("song_uuid")
                .eq("user_id", value: userId)
                .order("seen_at", ascending: false)
                .limit(limit)
                .execute()
                .value
            var result: Set<UUID> = []
            for r in rows {
                if let id = UUID(uuidString: r.song_uuid) { result.insert(id) }
            }
            return result
        } catch {
            return []
        }
    }
}


