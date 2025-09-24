import Foundation
import Supabase

// MARK: - Suspension Duration Enum
enum SuspensionDuration: String, CaseIterable, Identifiable {
    case oneHour = "1 Hour"
    case threeHours = "3 Hours"
    case oneDay = "1 Day"
    case threeDays = "3 Days"
    case oneWeek = "1 Week"
    case twoWeeks = "2 Weeks"
    case oneMonth = "1 Month"
    case permanent = "Permanent Ban"
    
    var id: String { self.rawValue }
    
    var timeInterval: TimeInterval {
        switch self {
        case .oneHour:
            return 60 * 60 // 1 hour
        case .threeHours:
            return 3 * 60 * 60 // 3 hours
        case .oneDay:
            return 24 * 60 * 60 // 1 day
        case .threeDays:
            return 3 * 24 * 60 * 60 // 3 days
        case .oneWeek:
            return 7 * 24 * 60 * 60 // 1 week
        case .twoWeeks:
            return 14 * 24 * 60 * 60 // 2 weeks
        case .oneMonth:
            return 30 * 24 * 60 * 60 // 30 days
        case .permanent:
            return 100 * 365 * 24 * 60 * 60 // 100 years (effectively permanent)
        }
    }
    
    var isPermanent: Bool {
        return self == .permanent
    }
}

@MainActor
class AdminService: ObservableObject {
    static let shared = AdminService()
    
    @Published var isLoading = false
    @Published var error: String?
    
    private let client = SupabaseClient(supabaseURL: URL(string: AppConfig.shared.supabaseUrl)!, supabaseKey: AppConfig.shared.supabaseAnonKey)
    
    private init() {}
    
    // MARK: - Report Management
    
    /// Fetch all reports for admin review
    func fetchReports() async throws -> AdminReports {
        isLoading = true
        defer { isLoading = false }
        

        
        // Check if user is admin
        guard try await isAdmin() else {
            throw NSError(domain: "AdminService", code: 403, userInfo: [NSLocalizedDescriptionKey: "Access denied. Admin privileges required."])
        }
        
        // Fetch all review reports and filter them
        let allReviewReports: [ReviewReport] = try await client.database
            .from("review_reports")
            .select("*")
            .order("created_at", ascending: false)
            .limit(100)
            .execute()
            .value
        

        
        // Filter the reports
        let reviewReports = allReviewReports.filter { $0.reviewId != nil }
        let discoveryReportData = allReviewReports.filter { $0.discoveryId != nil }
        
        // Convert ReviewReport objects to DiscoveryReport objects
        let discoveryReports = discoveryReportData.map { reviewReport in
            DiscoveryReport(
                id: reviewReport.id,
                discoveryId: reviewReport.discoveryId,
                reason: reviewReport.reason,
                comments: reviewReport.comments,
                createdAt: reviewReport.createdAt,
                reportedByUserId: reviewReport.reportedByUserId
            )
        }
        
        // Fetch comment reports
        let commentReports: [CommentReport] = try await client.database
            .from("comment_reports")
            .select("*")
            .order("created_at", ascending: false)
            .limit(50)
            .execute()
            .value

        // Fetch user reports
        let userReports: [UserReport] = try await client.database
            .from("user_reports")
            .select("*")
            .order("created_at", ascending: false)
            .limit(50)
            .execute()
            .value
        
        let result = AdminReports(
            reviewReports: reviewReports,
            commentReports: commentReports,
            discoveryReports: discoveryReports,
            userReports: userReports,
            totalCount: reviewReports.count + commentReports.count + discoveryReports.count + userReports.count
        )
        

        return result
    }
    
    /// Check if current user is admin
    private func isAdmin() async throws -> Bool {
        // Get current user profile from ProfileService
        guard let user = AuthService.shared.session?.user else { return false }
        
        // Fetch the user's profile to check admin status
        let profile = try await ProfileService.shared.fetchUserProfile(userId: user.id.uuidString)
        return profile.is_admin == true
    }
    
    /// Public method to check if current user is admin (for debugging)
    func checkCurrentUserAdminStatus() async -> Bool {
        do {
            return try await isAdmin()
        } catch {
            return false
        }
    }
    
    /// Check if the is_admin field exists in the profiles table (for debugging)
    func checkDatabaseSchema() async -> Bool {
        do {
            // Try to select the is_admin field from profiles table
            let _: [Profile] = try await client.database
                .from("profiles")
                .select("id, is_admin")
                .limit(1)
                .execute()
                .value
            
            return true
        } catch {
            return false
        }
    }
    
    /// Check if the report tables exist (for debugging)
    func checkReportTables() async -> [String: Bool] {
        var results: [String: Bool] = [:]
        
        // Check review_reports table (handles both reviews and discoveries)
        do {
            let _: [String] = try await client.database
                .from("review_reports")
                .select("id")
                .limit(1)
                .execute()
                .value
            results["review_reports"] = true
        } catch {
            results["review_reports"] = false
        }
        
        // Check comment_reports table
        do {
            let _: [String] = try await client.database
                .from("comment_reports")
                .select("id")
                .limit(1)
                .execute()
                .value
            results["comment_reports"] = true
        } catch {
            results["comment_reports"] = false
        }
        
        return results
    }
    
    /// Remove content based on reports
    func removeContent(contentType: String, contentId: String, reason: String? = nil) async throws {
        isLoading = true
        defer { isLoading = false }
        
        // Check if user is admin
        guard try await isAdmin() else {
            throw NSError(domain: "AdminService", code: 403, userInfo: [NSLocalizedDescriptionKey: "Access denied. Admin privileges required."])
        }
        
        let removalReason = reason ?? "Content removed by moderator"
        let removedAt = Date().iso8601String
        
        switch contentType {
        case "review":
            try await client.database
                .from("reviews")
                .delete()
                .eq("id", value: contentId)
                .execute()
                
        case "comment":
            try await client.database
                .from("review_comments")
                .delete()
                .eq("id", value: contentId)
                .execute()
                
        case "discovery":
            try await client.database
                .from("discoveries")
                .delete()
                .eq("id", value: contentId)
                .execute()
                
        default:
            throw NSError(domain: "AdminService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid content type"])
        }
    }
    
    // MARK: - Content Fetching for Admin Review
    
    /// Fetch a specific review for admin review
    func fetchReviewForAdmin(reviewId: String) async throws -> UserFavorite? {
        guard try await isAdmin() else {
            throw NSError(domain: "AdminService", code: 403, userInfo: [NSLocalizedDescriptionKey: "Access denied. Admin privileges required."])
        }
        
        let reviews: [UserFavorite] = try await client.database
            .from("reviews")
            .select("*")
            .eq("id", value: reviewId)
            .limit(1)
            .execute()
            .value
        
        return reviews.first
    }
    
    /// Fetch a specific comment for admin review
    func fetchCommentForAdmin(commentId: String) async throws -> ReviewComment? {
        guard try await isAdmin() else {
            throw NSError(domain: "AdminService", code: 403, userInfo: [NSLocalizedDescriptionKey: "Access denied. Admin privileges required."])
        }
        
        let comments: [ReviewComment] = try await client.database
            .from("review_comments")
            .select("*")
            .eq("id", value: commentId)
            .limit(1)
            .execute()
            .value
        
        return comments.first
    }
    
    /// Fetch a specific discovery for admin review
    func fetchDiscoveryForAdmin(discoveryId: String) async throws -> Discovery? {
        guard try await isAdmin() else {
            throw NSError(domain: "AdminService", code: 403, userInfo: [NSLocalizedDescriptionKey: "Access denied. Admin privileges required."])
        }
        
        let discoveries: [Discovery] = try await client.database
            .from("discoveries")
            .select("*")
            .eq("id", value: discoveryId)
            .limit(1)
            .execute()
            .value
        
        return discoveries.first
    }
    
    /// Fetch user profile for admin review
    func fetchUserProfileForAdmin(userId: String) async throws -> Profile? {
        guard try await isAdmin() else {
            throw NSError(domain: "AdminService", code: 403, userInfo: [NSLocalizedDescriptionKey: "Access denied. Admin privileges required."])
        }
        
        let profiles: [Profile] = try await client.database
            .from("profiles")
            .select("*")
            .eq("id", value: userId)
            .limit(1)
            .execute()
            .value
        
        return profiles.first
    }
    
    /// Suspend a user for a specified duration
    func suspendUser(userId: String, duration: SuspensionDuration, reason: String? = nil) async throws {
        isLoading = true
        defer { isLoading = false }
        
        // Calculate suspension end date
        let suspensionEndDate = Date().addingTimeInterval(duration.timeInterval)
        let suspensionEndString = suspensionEndDate.iso8601String
        
        struct SuspensionUpdate: Encodable {
            let suspended_until: String
            let suspension_reason: String
        }
        
        let updateData = SuspensionUpdate(
            suspended_until: suspensionEndString,
            suspension_reason: reason ?? "Violation of community guidelines"
        )
        
        // First, try to update with suspension_count
        do {
            struct SuspensionUpdateWithCount: Encodable {
                let suspended_until: String
                let suspension_reason: String
                let suspension_count: Int
            }
            
            // Get current suspension count
            let profiles: [Profile] = try await client.database
                .from("profiles")
                .select("suspension_count")
                .eq("id", value: userId)
                .limit(1)
                .execute()
                .value
            
            let currentCount = profiles.first?.suspension_count ?? 0
            let newCount = currentCount + 1
            
            let updateDataWithCount = SuspensionUpdateWithCount(
                suspended_until: suspensionEndString,
                suspension_reason: reason ?? "Violation of community guidelines",
                suspension_count: newCount
            )
            
            _ = try await client.database
                .from("profiles")
                .update(updateDataWithCount)
                .eq("id", value: userId)
                .execute()
        } catch {
            // If suspension_count column doesn't exist, fall back to basic suspension
            _ = try await client.database
                .from("profiles")
                .update(updateData)
                .eq("id", value: userId)
                .execute()
        }
    }
    
    /// Unsuspend a user (remove suspension)
    func unsuspendUser(userId: String) async throws {
        isLoading = true
        defer { isLoading = false }
        
        struct UnsuspensionUpdate: Encodable {
            let suspended_until: String?
            let suspension_reason: String?
        }
        
        let updateData = UnsuspensionUpdate(
            suspended_until: nil,
            suspension_reason: nil
        )
        
        _ = try await client.database
            .from("profiles")
            .update(updateData)
            .eq("id", value: userId)
            .execute()
    }
    
    /// Ban a user (soft ban by marking account as inactive) - keeping for backward compatibility
    func banUser(userId: String, reason: String? = nil) async throws {
        isLoading = true
        defer { isLoading = false }
        
        struct BanUpdate: Encodable {
            let is_active: Bool
            let banned_at: String
            let ban_reason: String
        }
        
        let updateData = BanUpdate(
            is_active: false,
            banned_at: Date().iso8601String,
            ban_reason: reason ?? "Violation of community guidelines"
        )
        
        _ = try await client.database
            .from("profiles")
            .update(updateData)
            .eq("id", value: userId)
            .execute()
    }
    
    /// Unban a user
    func unbanUser(userId: String) async throws {
        isLoading = true
        defer { isLoading = false }
        
        struct UnbanUpdate: Encodable {
            let is_active: Bool
            let banned_at: String?
            let ban_reason: String?
        }
        
        let updateData = UnbanUpdate(
            is_active: true,
            banned_at: nil,
            ban_reason: nil
        )
        
        _ = try await client.database
            .from("profiles")
            .update(updateData)
            .eq("id", value: userId)
            .execute()
    }
    
    /// Dismiss a report (delete the report record without removing content)
    func dismissReport(reportId: String, contentType: String) async throws {
        isLoading = true
        defer { isLoading = false }
        

        
        guard try await isAdmin() else {
            throw NSError(domain: "AdminService", code: 403, userInfo: [NSLocalizedDescriptionKey: "Access denied. Admin privileges required."])
        }
        
        switch contentType.lowercased() {
        case "review", "discovery":
            let result = try await client.database
                .from("review_reports")
                .delete()
                .eq("id", value: reportId)
                .execute()
        case "comment":
            let result = try await client.database
                .from("comment_reports")
                .delete()
                .eq("id", value: reportId)
                .execute()
        case "user":
            let result = try await client.database
                .from("user_reports")
                .delete()
                .eq("id", value: reportId)
                .execute()
        default:
            throw NSError(domain: "AdminService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid content type"])
        }
        

    }
    
    /// Make a user an admin (use this to set up your first admin)
    func makeUserAdmin(userId: String) async throws {
        isLoading = true
        defer { isLoading = false }
        
        struct AdminUpdate: Encodable {
            let is_admin: Bool
        }
        
        let updateData = AdminUpdate(is_admin: true)
        
        _ = try await client.database
            .from("profiles")
            .update(updateData)
            .eq("id", value: userId)
            .execute()
    }
    
    /// Remove admin privileges from a user
    func removeUserAdmin(userId: String) async throws {
        isLoading = true
        defer { isLoading = false }
        
        struct AdminUpdate: Encodable {
            let is_admin: Bool
        }
        
        
        let updateData = AdminUpdate(is_admin: false)
        
        _ = try await client.database
            .from("profiles")
            .update(updateData)
            .eq("id", value: userId)
            .execute()
    }
    
    /// Get moderation statistics
    func getModerationStats() async throws -> ModerationStats {
        isLoading = true
        defer { isLoading = false }
        
        // Get total reports
        let allReviewReports: [ReportCount] = try await client.database
            .from("review_reports")
            .select("created_at, review_id, discovery_id")
            .gte("created_at", value: Date().addingTimeInterval(-7 * 24 * 60 * 60).iso8601String)
            .execute()
            .value
        
        let reviewReports = allReviewReports.filter { $0.reviewId != nil }
        let discoveryReports = allReviewReports.filter { $0.discoveryId != nil }
        
        let commentReports: [ReportCount] = try await client.database
            .from("comment_reports")
            .select("created_at")
            .gte("created_at", value: Date().addingTimeInterval(-7 * 24 * 60 * 60).iso8601String)
            .execute()
            .value
        
        // Get banned users count
        let bannedUsers: [BannedUserCount] = try await client.database
            .from("profiles")
            .select("id")
            .eq("is_active", value: false)
            .execute()
            .value
        
        return ModerationStats(
            totalReports: reviewReports.count + commentReports.count + discoveryReports.count,
            reviewReports: reviewReports.count,
            commentReports: commentReports.count,
            discoveryReports: discoveryReports.count,
            bannedUsers: bannedUsers.count,
            period: "7 days"
        )
    }
}

// MARK: - Supporting Types

struct AdminReports: Codable {
    let reviewReports: [ReviewReport]
    let commentReports: [CommentReport]
    let discoveryReports: [DiscoveryReport]
    let userReports: [UserReport]
    let totalCount: Int
}

struct ReviewReport: Codable, Identifiable {
    let id: String
    let reviewId: String?
    let discoveryId: String?
    let reason: String
    let comments: String?
    let createdAt: String
    let reportedByUserId: String
    
    enum CodingKeys: String, CodingKey {
        case id, reason, comments
        case reviewId = "review_id"
        case discoveryId = "discovery_id"
        case createdAt = "created_at"
        case reportedByUserId = "reported_by_user_id"
    }
}


struct CommentReport: Codable, Identifiable {
    let id: String
    let commentId: String?
    let reason: String
    let comments: String?
    let createdAt: String
    let reportedByUserId: String
    
    enum CodingKeys: String, CodingKey {
        case id, reason, comments
        case commentId = "comment_id"
        case createdAt = "created_at"
        case reportedByUserId = "reported_by_user_id"
    }
}

struct DiscoveryReport: Codable, Identifiable {
    let id: String
    let discoveryId: String?
    let reason: String
    let comments: String?
    let createdAt: String
    let reportedByUserId: String
    
    enum CodingKeys: String, CodingKey {
        case id, reason, comments
        case discoveryId = "discovery_id"
        case createdAt = "created_at"
        case reportedByUserId = "reported_by_user_id"
    }
}

struct UserReport: Codable, Identifiable {
    let id: String
    let reportedUserId: String
    let reason: String
    let comments: String?
    let createdAt: String
    let reportedByUserId: String

    enum CodingKeys: String, CodingKey {
        case id, reason, comments
        case reportedUserId = "reported_user_id"
        case createdAt = "created_at"
        case reportedByUserId = "reported_by_user_id"
    }
}

struct ReporterData: Codable {
    let username: String?
    let displayName: String?
    
    enum CodingKeys: String, CodingKey {
        case username
        case displayName = "display_name"
    }
}

struct ModerationStats: Codable {
    let totalReports: Int
    let reviewReports: Int
    let commentReports: Int
    let discoveryReports: Int
    let bannedUsers: Int
    let period: String
}

struct ReportCount: Codable {
    let createdAt: String
    let reviewId: String?
    let discoveryId: String?
    
    enum CodingKeys: String, CodingKey {
        case createdAt = "created_at"
        case reviewId = "review_id"
        case discoveryId = "discovery_id"
    }
}

struct BannedUserCount: Codable {
    let id: String
} 
