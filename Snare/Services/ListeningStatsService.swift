import Foundation
import Supabase

@MainActor
class ListeningStatsService {
    static let shared = ListeningStatsService()
    
    private let client: SupabaseClient
    private let supabaseUrl = AppConfig.shared.supabaseUrl
    private let supabaseKey = AppConfig.shared.supabaseAnonKey
    
    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
    }
    
    
    // MARK: - Listening Stats
    
    // Fetch top songs for a user since a given date
    func getTopSongs(userId: String, since: Date? = nil, limit: Int = 10) async throws -> [SongWithPlays] {
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_top_songs")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        var body: [String: Any] = [
            "p_user_id": userId,
            "p_limit": limit
        ]
        if let since = since {
            let formatter = ISO8601DateFormatter()
            body["p_since"] = formatter.string(from: since)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: request)
        if let jsonString = String(data: data, encoding: .utf8) {
            print("[ListeningStatsService] getTopSongs raw response: \(jsonString)")
        }
        let rows = try JSONDecoder().decode([SongWithPlays].self, from: data)
        return rows
    }
    
    
    // Fetch top albums for a user since a given date
    func getTopAlbums(userId: String, since: Date? = nil, limit: Int = 10) async throws -> [AlbumWithPlays] {
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_top_albums_aggregated")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        var body: [String: Any] = [
            "p_user_id": userId,
            "p_limit": limit
        ]
        if let since = since {
            let formatter = ISO8601DateFormatter()
            body["p_since"] = formatter.string(from: since)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: request)
        if let jsonString = String(data: data, encoding: .utf8) {
            print("[ListeningStatsService] getTopAlbums (aggregated) raw response: \(jsonString)")
        }
        let rows = try JSONDecoder().decode([AlbumWithPlays].self, from: data)
        return rows
    }
    
    // Fetch top artists for a user since a given date
    func getTopArtists(userId: String, since: Date? = nil, limit: Int = 10) async throws -> [ArtistWithPlays] {
        print("[ListeningStatsService] 🚀 Calling get_top_artists with userId=\(userId) limit=\(limit) since=\(since?.description ?? "nil")")
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_top_artists")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        var body: [String: Any] = [
            "p_user_id": userId,
            "p_limit": limit
        ]
        if let since = since {
            let formatter = ISO8601DateFormatter()
            body["p_since"] = formatter.string(from: since)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: request)
        if let jsonString = String(data: data, encoding: .utf8) {
            print("[ListeningStatsService] getTopArtists raw response: \(jsonString)")
        }
        let rows = try JSONDecoder().decode([ArtistWithPlays].self, from: data)
        return rows
    }
    
    // Fetch user song stats by month
    func fetchUserSongStatsByMonth(userId: String) async throws -> [SongMonthlyStat] {
        let response = try await client
            .rpc("get_user_song_stats_by_month", params: ["user_id": userId])
            .execute()
        let data = try JSONSerialization.data(withJSONObject: response.value as Any)
        return try JSONDecoder().decode([SongMonthlyStat].self, from: data)
    }
}

// MARK: - Supporting Data Structures

struct SongMonthlyStat: Decodable, Identifiable {
    let id = UUID()
    let userId: String
    let username: String?
    let songId: String
    let title: String
    let artist: String
    let album: String
    let albumArtUrl: String
    let month: String // ISO8601 string
    let playCount: Int
    
    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case username
        case songId = "song_id"
        case title
        case artist
        case album
        case albumArtUrl = "album_art_url"
        case month
        case playCount = "play_count"
    }
}