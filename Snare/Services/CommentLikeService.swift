import Foundation
import Supabase

@MainActor
class CommentLikeService: ObservableObject {
    static let shared = CommentLikeService()
    private let client: SupabaseClient
    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
    }

    func likeComment(_ commentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        
        // Create a simple dictionary for the database insert
        let likeData = [
            "user_id": userId.uuidString,
            "comment_id": commentId.uuidString
        ]
        
        do {
            let result = try await client.database
                .from("comment_likes")
                .insert(likeData)
                .execute()
            
            // Remove manual notification creation to prevent duplicates
            // await sendLikeNotification(for: commentId, from: userId.uuidString)
        } catch {
            print("🔍 [CommentLikeService] Error creating comment like: \(error)")
            print("🔍 [CommentLikeService] Error details: \(error.localizedDescription)")
            
            // Check for duplicate error (code 23505)
            if error.localizedDescription.contains("23505") || error.localizedDescription.contains("duplicate") {
                print("🔍 [CommentLikeService] Duplicate like ignored")
                return
            }
            
            throw error
        }
    }

    func unlikeComment(_ commentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        _ = try await client.database
            .from("comment_likes")
            .delete()
            .eq("comment_id", value: commentId.uuidString)
            .eq("user_id", value: userId.uuidString)
            .execute()
    }

    func hasLikedComment(_ commentId: UUID) async throws -> Bool {
        let userId = try await client.auth.session.user.id
        let response = try await client.database
            .from("comment_likes")
            .select("comment_id", head: true, count: .exact)
            .eq("comment_id", value: commentId.uuidString)
            .eq("user_id", value: userId.uuidString)
            .limit(1)
            .execute()
        return (response.count ?? 0) > 0
    }

    func getLikeCount(for commentId: UUID) async throws -> Int {
        let response = try await client.database
            .from("comment_likes")
            .select("*", head: true, count: .exact)
            .eq("comment_id", value: commentId.uuidString)
            .execute()
        return response.count ?? 0
    }
    
    // MARK: - Notification Helpers (Deprecated - Now handled by database triggers)
    
    // These functions are no longer needed as notifications are handled by database triggers
    // Keeping for reference but they should not be called
} 