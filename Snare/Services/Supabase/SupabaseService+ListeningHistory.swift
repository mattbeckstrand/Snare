import Foundation

@MainActor
extension SupabaseService {
    // MARK: - Listening History (Async REST)
    func fetchUserListeningHistoryAsync(userID: String) async throws -> [ListeningHistory] {
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history?user_id=eq.\(userID)&order=timestamp.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([ListeningHistory].self, from: data)
    }

    func trackListeningAsync(entry: ListeningHistory) async throws {
        guard AuthService.shared.session != nil else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(entry)
        let (_, _) = try await URLSession.shared.data(for: request)
    }

    // MARK: - Listening History Operations (Database)
    // NOTE: canonical save/clear helpers live in SupabaseService.swift.

    // Duplicate cache helpers removed; use SupabaseService.swift

    // Duplicate cache helpers removed; use SupabaseService.swift

    // Duplicate cache helpers removed; use SupabaseService.swift

    // Duplicate cache helpers removed; use SupabaseService.swift

    // Note: canonical implementation of `fetchListeningHistory` lives in `SupabaseService.swift`.
}


