import Foundation
import Supabase

private struct PlatformConnectionUpsert: Encodable {
    let user_id: UUID
    let platform_id: UUID
    let access_token: String
    let refresh_token: String?
    let token_expires_at: Date?
    let is_active: Bool
    let status: String
}

@MainActor
class PlatformConnectionService {
    static let shared = PlatformConnectionService()
    
    private let client = SupabaseClient(
        supabaseURL: URL(string: AppConfig.shared.supabaseUrl)!,
        supabaseKey: AppConfig.shared.supabaseAnonKey
    )
    
    // Hardcoded platform IDs. Consider moving these to a shared config.
    private let spotifyPlatformId = "b715612c-4085-45a6-9894-83c77448d6e5"
    private let appleMusicPlatformId = "245d86e8-4d9a-4e6b-8c6c-551b3830f4af"

    private init() {}

    /// Create or update a platform connection for a user
    func createOrUpdateConnection(
        userId: UUID,
        platform: String,
        accessToken: String,
        refreshToken: String,
        expiresAt: Date,
        status: String = "active"
    ) async throws {
        
        let platformId: UUID
        switch platform.lowercased() {
        case "spotify":
            platformId = UUID(uuidString: spotifyPlatformId)!
        case "apple_music":
            platformId = UUID(uuidString: appleMusicPlatformId)!
        default:
            throw NSError(domain: "PlatformConnectionService", code: 0, userInfo: [NSLocalizedDescriptionKey: "Unsupported platform: \(platform)"])
        }

        let connection = PlatformConnectionUpsert(
            user_id: userId,
            platform_id: platformId,
            access_token: accessToken,
            refresh_token: refreshToken,
            token_expires_at: expiresAt,
            is_active: true,
            status: status
        )
        
        // Use upsert to either create a new record or update an existing one
        try await client.database
            .from("platform_connections")
            .upsert(connection, onConflict: "user_id, platform_id")
            .execute()
    }

    /// Create or update a platform connection for Apple Music (which doesn't use traditional tokens)
    func createOrUpdateAppleMusicConnection(userId: UUID) async throws {
        let platformId = UUID(uuidString: appleMusicPlatformId)!
        
        print("[DEBUG] PlatformConnectionService: Creating/updating Apple Music connection for user \(userId)")
        
        let connection = PlatformConnectionUpsert(
            user_id: userId,
            platform_id: platformId,
            access_token: "apple_music_authorized", // Apple Music uses system-level auth
            refresh_token: nil,
            token_expires_at: nil, // Apple Music authorization doesn't expire in the traditional sense
            is_active: true,
            status: "active"
        )
        
        print("[DEBUG] PlatformConnectionService: Platform connection data - platformId: \(platformId), isActive: true")
        
        // Use upsert to either create a new record or update an existing one
        try await client.database
            .from("platform_connections")
            .upsert(connection, onConflict: "user_id, platform_id")
            .execute()
        
        print("[DEBUG] PlatformConnectionService: Successfully created/updated Apple Music connection")
    }

    /// Fetch a user's platform connection
    func getConnection(userId: UUID, platform: String) async throws -> PlatformConnection? {
        let platformId: UUID
        switch platform.lowercased() {
        case "spotify":
            platformId = UUID(uuidString: spotifyPlatformId)!
        case "apple_music":
            platformId = UUID(uuidString: appleMusicPlatformId)!
        default:
            throw NSError(domain: "PlatformConnectionService", code: 0, userInfo: [NSLocalizedDescriptionKey: "Unsupported platform: \(platform)"])
        }

        let response: [PlatformConnection] = try await client.database
            .from("platform_connections")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("platform_id", value: platformId.uuidString)
            .eq("is_active", value: true)
            .limit(1)
            .execute()
            .value
        
        return response.first
    }

    /// Deactivate a user's platform connection
    func deactivateConnection(userId: UUID, platform: String) async throws {
        let platformId: UUID
        switch platform.lowercased() {
        case "spotify":
            platformId = UUID(uuidString: spotifyPlatformId)!
        case "apple_music":
            platformId = UUID(uuidString: appleMusicPlatformId)!
        default:
            throw NSError(domain: "PlatformConnectionService", code: 0, userInfo: [NSLocalizedDescriptionKey: "Unsupported platform: \(platform)"])
        }

        let updates = ["is_active": false]
        
        try await client.database
            .from("platform_connections")
            .update(updates)
            .eq("user_id", value: userId.uuidString)
            .eq("platform_id", value: platformId.uuidString)
            .execute()
    }
} 