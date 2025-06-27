import Foundation
import Supabase

@MainActor
class FriendsService {
    static let shared = FriendsService()
    
    private let client: SupabaseClient
    private let supabaseUrl = AppConfig.shared.supabaseUrl
    private let supabaseKey = AppConfig.shared.supabaseAnonKey
    
    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
    }
    
    // MARK: - Friend Operations
    
    // Send a friend request to another user
    func sendFriendRequest(to userId: UUID) async throws {
        let currentUserId = try await client.auth.session.user.id
        let body: [String: Any] = [
            "user_id": currentUserId.uuidString,
            "friend_id": userId.uuidString,
            "status": "pending"
        ]
        let url = URL(string: "\(supabaseUrl)/rest/v1/friends")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode < 300 else {
            throw NSError(domain: "FriendsService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to send friend request"])
        }
    }
    
    // Get friend status for a user: 'friends', 'requested', or 'none'
    func getFriendStatus(for userId: UUID) async throws -> String {
        let currentUserId = try await client.auth.session.user.id
        let url = URL(string: "\(supabaseUrl)/rest/v1/friends?or=(and(user_id.eq.\(currentUserId.uuidString),friend_id.eq.\(userId.uuidString)),and(user_id.eq.\(userId.uuidString),friend_id.eq.\(currentUserId.uuidString)))")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (data, _) = try await URLSession.shared.data(for: request)
        let results = try JSONSerialization.jsonObject(with: data, options: []) as? [[String: Any]] ?? []
        if let row = results.first, let status = row["status"] as? String {
            if status == "accepted" { return "friends" }
            if status == "pending" {
                // If current user sent the request, show 'requested', else show 'none'
                if (row["user_id"] as? String) == currentUserId.uuidString {
                    return "requested"
                } else {
                    return "none" // incoming request, not shown as requested
                }
            }
        }
        return "none"
    }
    
    // Fetch all friends for the current user (accepted status)
    func fetchFriendsAsync() async throws -> [Profile] {
        let currentUserId = try await client.auth.session.user.id
        let url = URL(string: "\(supabaseUrl)/rest/v1/friends?or=(user_id.eq.\(currentUserId.uuidString),friend_id.eq.\(currentUserId.uuidString))&status=eq.accepted")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (data, _) = try await URLSession.shared.data(for: request)
        let friendRows = try JSONSerialization.jsonObject(with: data, options: []) as? [[String: Any]] ?? []
        var friendIds: [String] = []
        for row in friendRows {
            if let userId = row["user_id"] as? String, userId != currentUserId.uuidString {
                friendIds.append(userId)
            }
            if let friendId = row["friend_id"] as? String, friendId != currentUserId.uuidString {
                friendIds.append(friendId)
            }
        }
        if friendIds.isEmpty { return [] }
        // Fetch user profiles for these IDs
        let idsString = friendIds.map { "'\($0)'" }.joined(separator: ",")
        let profilesUrl = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=in.(\(idsString))")!
        var profilesRequest = URLRequest(url: profilesUrl)
        profilesRequest.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        profilesRequest.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (profilesData, _) = try await URLSession.shared.data(for: profilesRequest)
        return try JSONDecoder().decode([Profile].self, from: profilesData)
    }
}