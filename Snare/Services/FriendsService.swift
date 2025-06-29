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

    // Accept a friend request from another user
    func acceptFriendRequest(from userId: UUID) async throws {
        let currentUserId = try await client.auth.session.user.id
        let body: [String: Any] = ["status": "accepted"]
        let url = URL(string: "\(supabaseUrl)/rest/v1/friends?user_id=eq.\(userId.uuidString)&friend_id=eq.\(currentUserId.uuidString)")!
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode < 300 else {
            throw NSError(domain: "FriendsService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to accept friend request"])
        }
    }

    // Reject a friend request or remove a friend
    func removeFriend(userId: UUID) async throws {
        let currentUserId = try await client.auth.session.user.id
        let url = URL(string: "\(supabaseUrl)/rest/v1/friends?or=(and(user_id.eq.\(currentUserId.uuidString),friend_id.eq.\(userId.uuidString)),and(user_id.eq.\(userId.uuidString),friend_id.eq.\(currentUserId.uuidString)))")!
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode < 300 else {
            throw NSError(domain: "FriendsService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to remove friend"])
        }
    }

    // Fetch incoming friend requests for the current user
    func fetchIncomingRequests() async throws -> [Profile] {
        let currentUserId = try await client.auth.session.user.id
        let url = URL(string: "\(supabaseUrl)/rest/v1/friends?friend_id=eq.\(currentUserId.uuidString)&status=eq.pending&select=user_id")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (data, _) = try await URLSession.shared.data(for: request)
        let requestRows = try JSONSerialization.jsonObject(with: data, options: []) as? [[String: Any]] ?? []
        let requesterIds = requestRows.compactMap { $0["user_id"] as? String }
        if requesterIds.isEmpty { return [] }

        // Fetch user profiles for these IDs
        let idsString = requesterIds.map { "'\($0)'" }.joined(separator: ",")
        let profilesUrl = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=in.(\(idsString))")!
        var profilesRequest = URLRequest(url: profilesUrl)
        profilesRequest.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        profilesRequest.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (profilesData, _) = try await URLSession.shared.data(for: profilesRequest)
        return try JSONDecoder().decode([Profile].self, from: profilesData)
    }

    // Search for users by username
    func searchUsers(query: String) async throws -> [Profile] {
        print("[FriendsService] Searching for users with query: '\(query)'")
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        let pattern = "*\(query)*"
        let encodedPattern = pattern.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let urlString = "\(supabaseUrl)/rest/v1/profiles?username=ilike.\(encodedPattern)&limit=10"
        
        print("[FriendsService] Request URL: \(urlString)")
        
        guard let url = URL(string: urlString) else {
            print("[FriendsService] Error: Invalid URL")
            throw NSError(domain: "FriendsService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid URL"])
        }

        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let httpResponse = response as? HTTPURLResponse {
                print("[FriendsService] HTTP Status Code: \(httpResponse.statusCode)")
            }
            print("[FriendsService] Received data: \(String(data: data, encoding: .utf8) ?? "Unable to decode data")")
            
            let profiles = try JSONDecoder().decode([Profile].self, from: data)
            print("[FriendsService] Successfully decoded \(profiles.count) profiles.")
            return profiles
        } catch {
            print("[FriendsService] An error occurred: \(error.localizedDescription)")
            throw error
        }
    }
}