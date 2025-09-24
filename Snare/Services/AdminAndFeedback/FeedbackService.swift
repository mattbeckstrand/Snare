import Foundation
import Supabase

@MainActor
class FeedbackService: ObservableObject {
    static let shared = FeedbackService()
    private init() {}

    @Published var isSubmitting: Bool = false
    @Published var error: String?

    private let client = SupabaseService.shared.client
    private let authService = AuthService.shared

    struct SupportMessageInsert: Encodable {
        let id: String?
        let user_id: String?
        let subject: String
        let message: String
        let created_at: String?
    }

    func submit(subject: String, message: String) async throws {
        isSubmitting = true
        defer { isSubmitting = false }

        let userId = authService.session?.user.id.uuidString
        let insert = SupportMessageInsert(
            id: nil,
            user_id: userId,
            subject: subject,
            message: message,
            created_at: nil
        )

        try await client.database
            .from("support_messages")
            .insert(insert)
            .execute()
    }
} 