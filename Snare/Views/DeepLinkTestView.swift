import SwiftUI

struct DeepLinkTestView: View {
    @EnvironmentObject var deepLinkService: DeepLinkService
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            List {
                Section("Test Notification Deep Links") {
                    Button("Test Review Like") {
                        deepLinkService.testNotificationDeepLink(
                            type: .like,
                            reviewId: "test-review-123"
                        )
                        dismiss()
                    }
                    
                    Button("Test Discovery Like") {
                        deepLinkService.testNotificationDeepLink(
                            type: .like,
                            reviewId: "test-discovery-456",
                            contentType: "discovery"
                        )
                        dismiss()
                    }
                    
                    Button("Test Comment Like") {
                        deepLinkService.testNotificationDeepLink(
                            type: .like,
                            reviewId: "test-review-456",
                            commentId: "test-comment-789"
                        )
                        dismiss()
                    }
                    
                    Button("Test Follow Request") {
                        deepLinkService.testNotificationDeepLink(
                            type: .follow,
                            followerId: "test-follower-123"
                        )
                        dismiss()
                    }
                    
                    Button("Test Comment Notification") {
                        deepLinkService.testNotificationDeepLink(
                            type: .comment,
                            reviewId: "test-review-456"
                        )
                        dismiss()
                    }
                    
                    Button("Test Discovery Comment") {
                        deepLinkService.testNotificationDeepLink(
                            type: .comment,
                            reviewId: "test-discovery-789",
                            contentType: "discovery"
                        )
                        dismiss()
                    }
                    
                    Button("Test Comment Reply") {
                        deepLinkService.testNotificationDeepLink(
                            type: .comment,
                            reviewId: "test-review-456",
                            commentId: "test-comment-789"
                        )
                        dismiss()
                    }
                    
                    Button("Test Follow Notification") {
                        deepLinkService.testNotificationDeepLink(
                            type: .follow,
                            followerId: "550e8400-e29b-41d4-a716-446655440000"
                        )
                        dismiss()
                    }
                    
                    Button("Test Review Repost") {
                        deepLinkService.testNotificationDeepLink(
                            type: .repost,
                            contentType: "review",
                            contentId: "test-review-123"
                        )
                        dismiss()
                    }
                    
                    Button("Test Discovery Repost") {
                        deepLinkService.testNotificationDeepLink(
                            type: .repost,
                            contentType: "discovery",
                            contentId: "test-discovery-456"
                        )
                        dismiss()
                    }
                    
                    Button("Test Comment Repost") {
                        deepLinkService.testNotificationDeepLink(
                            type: .repost,
                            contentType: "comment",
                            contentId: "test-comment-789"
                        )
                        dismiss()
                    }
                    
                    Button("Test Listening Activity") {
                        deepLinkService.testNotificationDeepLink(type: .listeningActivity)
                        dismiss()
                    }
                    
                    Button("Test Message Notification") {
                        deepLinkService.testNotificationDeepLink(type: .message)
                        dismiss()
                    }
                }
                
                Section("Generated URLs") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Like URL:")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text(deepLinkService.generateTestURL(type: .like, reviewId: "test-review-123").absoluteString)
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Discovery Like URL:")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text(deepLinkService.generateTestURL(type: .like, reviewId: "test-discovery-456", contentType: "discovery").absoluteString)
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Follow URL:")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text(deepLinkService.generateTestURL(type: .follow, followerId: "550e8400-e29b-41d4-a716-446655440000").absoluteString)
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Repost URL:")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text(deepLinkService.generateTestURL(type: .repost, contentType: "review", contentId: "test-review-123").absoluteString)
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                    .padding(.vertical, 4)
                }
                
                Section("Database Setup") {
                    Button("Run Database Triggers") {
                        // This would typically open a web interface or run the SQL
                        print("🔗 [DeepLinkTestView] Database triggers should be run manually")
                    }
                    .foregroundColor(.orange)
                }
            }
            .navigationTitle("Deep Link Testing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    DeepLinkTestView()
        .environmentObject(DeepLinkService.shared)
} 