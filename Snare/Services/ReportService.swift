import Foundation
import Supabase

@MainActor
class ReportService: ObservableObject {
    static let shared = ReportService()

    @Published var isSubmitting = false
    @Published var error: String?

    private let client = SupabaseClient(supabaseURL: URL(string: AppConfig.shared.supabaseUrl)!, supabaseKey: AppConfig.shared.supabaseAnonKey)
    private let rateLimiter = RateLimiter.shared

    private init() {}

    /// Submits a report for a specific review.
    func submitReport(reviewId: UUID, reason: String, comments: String) async throws {
        // Check rate limit before starting
        let rateLimitResult = rateLimiter.checkRateLimit(.reportSubmission)
        guard rateLimitResult.allowed else {
            throw RateLimitError.rateLimitExceeded(rateLimitResult)
        }
        
        isSubmitting = true
        defer { isSubmitting = false }

        // Get current user ID
        guard let userId = try? await client.auth.session.user.id else {
            throw NSError(domain: "ReportService", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }

        struct ReviewReportPayload: Encodable {
            let review_id: String
            let reason: String
            let comments: String
            let reported_by_user_id: String
        }

        let reportDetails = ReviewReportPayload(
            review_id: reviewId.uuidString,
            reason: reason,
            comments: comments,
            reported_by_user_id: userId.uuidString
        )

        _ = try await client.database
            .from("review_reports")
            .insert(reportDetails)
            .execute()
    }
    
    /// Submits a report for a specific comment.
    func submitCommentReport(commentId: UUID, reason: String, comments: String) async throws {
        // Check rate limit before starting
        let rateLimitResult = rateLimiter.checkRateLimit(.reportSubmission)
        guard rateLimitResult.allowed else {
            throw RateLimitError.rateLimitExceeded(rateLimitResult)
        }
        isSubmitting = true
        defer { isSubmitting = false }

        // Get current user ID
        guard let userId = try? await client.auth.session.user.id else {
            throw NSError(domain: "ReportService", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }

        struct CommentReportPayload: Encodable {
            let reason: String
            let comments: String
            let reported_by_user_id: String
            let comment_id: String
        }

        let reportDetails = CommentReportPayload(
            reason: reason,
            comments: comments,
            reported_by_user_id: userId.uuidString,
            comment_id: commentId.uuidString
        )

        _ = try await client.database
            .from("comment_reports")
            .insert(reportDetails)
            .execute()
    }
    
    /// Submits a report for a specific discovery.
    func submitDiscoveryReport(discoveryId: UUID, reason: String, comments: String) async throws {
        // Check rate limit before starting
        let rateLimitResult = rateLimiter.checkRateLimit(.reportSubmission)
        guard rateLimitResult.allowed else {
            throw RateLimitError.rateLimitExceeded(rateLimitResult)
        }
        
        isSubmitting = true
        defer { isSubmitting = false }

        // Get current user ID
        guard let userId = try? await client.auth.session.user.id else {
            throw NSError(domain: "ReportService", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }

        struct DiscoveryReportPayload: Encodable {
            let discovery_id: String
            let reason: String
            let comments: String
            let reported_by_user_id: String
        }

        let reportDetails = DiscoveryReportPayload(
            discovery_id: discoveryId.uuidString,
            reason: reason,
            comments: comments,
            reported_by_user_id: userId.uuidString
        )

        _ = try await client.database
            .from("review_reports")
            .insert(reportDetails)
            .execute()
    }
    
    /// Submits a report for a specific user.
    func submitUserReport(reportedUserId: UUID, reason: String, comments: String) async throws {
        // Check rate limit before starting
        let rateLimitResult = rateLimiter.checkRateLimit(.reportSubmission)
        guard rateLimitResult.allowed else {
            throw RateLimitError.rateLimitExceeded(rateLimitResult)
        }
        
        isSubmitting = true
        defer { isSubmitting = false }

        // Get current user ID
        guard let userId = try? await client.auth.session.user.id else {
            throw NSError(domain: "ReportService", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }

        struct UserReportPayload: Encodable {
            let reported_user_id: String
            let reason: String
            let comments: String
            let reported_by_user_id: String
        }

        let reportDetails = UserReportPayload(
            reported_user_id: reportedUserId.uuidString,
            reason: reason,
            comments: comments,
            reported_by_user_id: userId.uuidString
        )

        _ = try await client.database
            .from("user_reports")
            .insert(reportDetails)
            .execute()
    }
    
    // MARK: - Rate Limiting Helpers
    
    /// Get current rate limit status for reports
    /// - Returns: RateLimitResult indicating current status
    func getReportRateLimitStatus() -> RateLimitResult {
        return rateLimiter.getRateLimitStatus(.reportSubmission)
    }
    
    /// Check if user can submit a report without actually submitting
    /// - Returns: True if user can submit, false if rate limited
    func canSubmitReport() -> Bool {
        return rateLimiter.getRateLimitStatus(.reportSubmission).allowed
    }
    
    /// Get formatted message about report rate limiting for UI display
    /// - Returns: Optional message to show user about rate limits
    func getReportLimitMessage() -> String? {
        let status = rateLimiter.getRateLimitStatus(.reportSubmission)
        
        if status.allowed {
            if status.remainingRequests <= 2 {
                return "You have \(status.remainingRequests) reports remaining this hour"
            }
            return nil
        } else {
            return "Rate limit reached. Try again in \(status.formattedResetTime)"
        }
    }
} 
