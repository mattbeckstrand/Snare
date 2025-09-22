import Foundation
import Supabase

@MainActor
final class FeatureRequestService: ObservableObject {
    static let shared = FeatureRequestService()
    private init() {}

    private let client = SupabaseService.shared.client

    struct FeatureRequest: Codable, Identifiable, Hashable {
        let id: UUID
        let title: String
        let description: String
        let status: String
        let votes_count: Int
        let comments_count: Int?
        let created_at: Date
        var user_vote_value: Int? // -1, 0, 1 (nil when unknown)
    }

    struct FeatureComment: Codable, Identifiable, Hashable {
        let id: UUID
        let request_id: UUID
        let body: String
        let created_at: Date
    }

    // MARK: - Admin DTOs
    struct AdminFeatureRequestRow: Decodable, Identifiable {
        let id: UUID
        let title: String
        let description: String
        let status: String
        let votes_count: Int
        let upvotes: Int
        let downvotes: Int
        let created_by: UUID
        let created_at: Date
    }

    struct AdminFeatureCommentRow: Decodable, Identifiable {
        let id: UUID
        let request_id: UUID
        let body: String
        let created_at: Date
        let user_id: UUID
    }

    enum SortMode: String, CaseIterable {
        case top
        case new
    }

    // Fetch list with optional search and sort
    func fetchRequests(search: String? = nil, sort: SortMode = .top, limit: Int = 50, offset: Int = 0) async throws -> [FeatureRequest] {
        var base = client.database
            .from("feature_requests_public")
            .select()

        if let s = search, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // simple ilike on title/description
            base = base.or("title.ilike.%\(s)%,description.ilike.%\(s)%")
        }

        let ordered: PostgrestTransformBuilder
        switch sort {
        case .top:
            ordered = base.order("votes_count", ascending: false)
        case .new:
            ordered = base.order("created_at", ascending: false)
        }

        let rows: [FeatureRequest] = try await ordered
            .limit(limit)
            .execute()
            .value

        let voteMap = try await fetchUserVotesMap()
        return rows.map { r in
            var rr = r
            rr.user_vote_value = voteMap[r.id]
            return rr
        }
    }

    private func fetchUserVotesMap() async throws -> [UUID: Int] {
        struct Row: Decodable { let request_id: UUID; let vote_value: Int }
        let rows: [Row] = try await client
            .rpc("user_votes_for_requests")
            .execute()
            .value
        var map: [UUID: Int] = [:]
        for r in rows { map[r.request_id] = r.vote_value }
        return map
    }

    func toggleVote(requestId: UUID, voteValue: Int) async throws {
        struct RPCParams: Encodable { let p_request_id: String; let p_vote_value: Int }
        _ = try await client
            .rpc("toggle_feature_vote", params: RPCParams(p_request_id: requestId.uuidString, p_vote_value: voteValue))
            .execute()
    }

    func createRequest(title: String, description: String) async throws -> UUID {
        print("[FeatureRequests][RPC] create_feature_request title=\(title.prefix(60)) descLen=\(description.count)")
        struct RPCParams: Encodable { let p_title: String; let p_description: String }
        // Expect RPC returning a scalar uuid
        let id: UUID = try await client
            .rpc("create_feature_request", params: RPCParams(p_title: title, p_description: description))
            .execute()
            .value
        print("[FeatureRequests][RPC] create_feature_request result id=\(id.uuidString)")
        return id
    }

    func fetchComments(requestId: UUID, limit: Int = 100, offset: Int = 0) async throws -> [FeatureComment] {
        let rows: [FeatureComment] = try await client.database
            .from("feature_comments_public")
            .select()
            .eq("request_id", value: requestId.uuidString)
            .order("created_at", ascending: true)
            .limit(limit)
            .execute()
            .value
        return rows
    }

    func addComment(requestId: UUID, body: String) async throws -> UUID {
        struct Row: Decodable { let add_feature_comment: UUID }
        struct RPCParams: Encodable { let p_request_id: String; let p_body: String }
        let row: Row = try await client
            .rpc("add_feature_comment", params: RPCParams(p_request_id: requestId.uuidString, p_body: body))
            .single()
            .execute()
            .value
        return row.add_feature_comment
    }

    // MARK: - Admin APIs
    func adminListFeatureRequests(search: String? = nil, limit: Int = 100, offset: Int = 0) async throws -> [AdminFeatureRequestRow] {
        struct RPCParams: Encodable { let p_search: String?; let p_limit: Int; let p_offset: Int }
        let rows: [AdminFeatureRequestRow] = try await client
            .rpc("admin_list_feature_requests", params: RPCParams(p_search: (search?.isEmpty == true ? nil : search), p_limit: limit, p_offset: offset))
            .execute()
            .value
        return rows
    }

    func adminListFeatureComments(requestId: UUID) async throws -> [AdminFeatureCommentRow] {
        struct RPCParams: Encodable { let p_request_id: String }
        let rows: [AdminFeatureCommentRow] = try await client
            .rpc("admin_list_feature_comments", params: RPCParams(p_request_id: requestId.uuidString))
            .execute()
            .value
        return rows
    }

    func adminSetFeatureStatus(requestId: UUID, status: String) async throws {
        struct RPCParams: Encodable { let p_request_id: String; let p_status: String }
        _ = try await client
            .rpc("admin_set_feature_status", params: RPCParams(p_request_id: requestId.uuidString, p_status: status))
            .execute()
    }

    func adminDeleteFeatureRequest(requestId: UUID) async throws {
        struct RPCParams: Encodable { let p_request_id: String }
        _ = try await client
            .rpc("admin_delete_feature_request", params: RPCParams(p_request_id: requestId.uuidString))
            .execute()
    }

    func adminDeleteFeatureComment(commentId: UUID) async throws {
        struct RPCParams: Encodable { let p_comment_id: String }
        _ = try await client
            .rpc("admin_delete_feature_comment", params: RPCParams(p_comment_id: commentId.uuidString))
            .execute()
    }
}


