import Foundation
import Supabase

@MainActor
class ReportService: ObservableObject {
    static let shared = ReportService()

    @Published var isSubmitting = false
    @Published var error: String?

    private let client = SupabaseClient(supabaseURL: URL(string: AppConfig.shared.supabaseUrl)!, supabaseKey: AppConfig.shared.supabaseAnonKey)

    private init() {}

    /// Submits a report for a specific review.
    func submitReport(reviewId: UUID, reason: String, comments: String) async throws {
        isSubmitting = true
        defer { isSubmitting = false }

        struct Payload: Encodable {
            let review_id: String
            let reason: String
            let comments: String
        }

        let reportDetails = Payload(
            review_id: reviewId.uuidString,
            reason: reason,
            comments: comments
        )

        _ = try await client.functions.invoke("create-report", options: FunctionInvokeOptions(body: reportDetails))
    }
    
    /// Submits a report for a specific comment.
    func submitCommentReport(commentId: UUID, reason: String, comments: String) async throws {
        print("[DEBUG] ReportService: Submitting report for commentId: \(commentId.uuidString)")
        isSubmitting = true
        defer { isSubmitting = false }

        struct CommentReportPayload: Encodable {
            let comment_id: String
            let reason: String
            let comments: String
        }

        let reportDetails = CommentReportPayload(
            comment_id: commentId.uuidString,
            reason: reason,
            comments: comments
        )
        print("[DEBUG] ReportService: Payload: \(reportDetails)")

        _ = try await client.functions.invoke("create-comment-report", options: FunctionInvokeOptions(body: reportDetails))
        print("[DEBUG] ReportService: Invocation successful for commentId: \(commentId.uuidString)")
    }
    
    /// Submits a report for a specific discovery.
    func submitDiscoveryReport(discoveryId: UUID, reason: String, comments: String) async throws {
        print("[DEBUG] ReportService: Submitting report for discoveryId: \(discoveryId.uuidString)")
        isSubmitting = true
        defer { isSubmitting = false }

        struct DiscoveryReportPayload: Encodable {
            let discovery_id: String
            let reason: String
            let comments: String
        }

        let reportDetails = DiscoveryReportPayload(
            discovery_id: discoveryId.uuidString,
            reason: reason,
            comments: comments
        )
        print("[DEBUG] ReportService: Payload: \(reportDetails)")

        _ = try await client.functions.invoke("create-discovery-report", options: FunctionInvokeOptions(body: reportDetails))
        print("[DEBUG] ReportService: Invocation successful for discoveryId: \(discoveryId.uuidString)")
    }
} 
