import Foundation

@MainActor
extension SupabaseService {
    // MARK: - Platform Connections (Async)
    func fetchUserPlatformConnectionsAsync() async throws -> [PlatformConnection] {
        guard let session = AuthService.shared.session else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        return try await client.database
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: session.user.id.uuidString)
            .eq("is_active", value: true)
            .execute()
            .value
    }

    func fetchPlatformConnectionsAsync() async throws -> [PlatformConnection] {
        guard AuthService.shared.session != nil else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        let userIdString = AuthService.shared.session?.user.id.uuidString ?? ""
        let url = URL(string: "\(supabaseUrl)/rest/v1/platform_connections?user_id=eq.\(userIdString)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (data, _) = try await URLSession.shared.data(for: request)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([PlatformConnection].self, from: data)
    }

    // MARK: - CRUD
    func savePlatformConnection(_ connection: PlatformConnection) async throws {
        try await client
            .from("platform_connections")
            .insert(connection)
            .execute()
    }

    func fetchPlatformConnections(userId: UUID) async throws -> [PlatformConnection] {
        return try await client
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: userId.uuidString)
            .eq("is_active", value: true)
            .execute()
            .value
    }

    func fetchAllPlatformConnections(userId: UUID) async throws -> [PlatformConnection] {
        return try await client
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: userId.uuidString)
            .execute()
            .value
    }

    func updatePlatformConnection(_ connection: PlatformConnection) async throws {
        try await client
            .from("platform_connections")
            .update(connection)
            .eq("id", value: connection.id)
            .execute()
    }
}


