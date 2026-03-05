import Foundation

@MainActor
extension SupabaseService {
    // MARK: - Music Platform Integration
    func fetchMusicPlatforms() async throws -> [MusicPlatform] {
        let url = URL(string: "\(supabaseUrl)/rest/v1/music_platforms?select=*&is_active=eq.true")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([MusicPlatform].self, from: data)
    }

    func updatePrimaryMusicPlatform(platformID: String) async throws -> Profile {
        guard AuthService.shared.session != nil else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        let userId = AuthService.shared.session?.user.id.uuidString ?? ""
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=eq.\(userId)")!
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let body: [String: Any] = ["primary_music_platform": platformID]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        let (_, _) = try await URLSession.shared.data(for: request)
        return try await self.fetchUserProfileAsync(userId: userId)
    }
}
