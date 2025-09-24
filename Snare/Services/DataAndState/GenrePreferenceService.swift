import Foundation
import Supabase

@MainActor
final class GenrePreferenceService {
    static let shared = GenrePreferenceService()
    private let client: SupabaseClient
    private init() { client = SupabaseService.shared.client }

    struct GenreRow: Encodable {
        let user_id: String
        let genre: String
        let weight: Int
    }

    func saveGenres(_ genres: [String], weight: Int = 1) async throws {
        let session = try await client.auth.session
        let userId = session.user.id.uuidString

        // Delete existing
        _ = try await client
            .from("user_genre_preferences")
            .delete()
            .eq("user_id", value: userId)
            .execute()

        // Insert new
        let rows = genres.map { GenreRow(user_id: userId, genre: $0, weight: weight) }
        _ = try await client
            .from("user_genre_preferences")
            .insert(rows)
            .execute()
    }

    func fetchGenres() async throws -> [String] {
        struct Row: Decodable { let genre: String }
        let session = try await client.auth.session
        let userId = session.user.id.uuidString
        let rows: [Row] = try await client
            .from("user_genre_preferences")
            .select("genre")
            .eq("user_id", value: userId)
            .execute()
            .value
        return rows.map { $0.genre }
    }
}


