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
} 
