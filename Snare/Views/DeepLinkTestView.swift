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
                    
                    Button("Test Repost Notification") {
                        deepLinkService.testNotificationDeepLink(
                            type: .repost,
                            reviewId: "test-review-789",
                            contentType: "review",
                            contentId: "test-content-abc"
                        )
                        dismiss()
                    }
                    
                    Button("Test Repost Discovery") {
                        deepLinkService.testNotificationDeepLink(
                            type: .repost,
                            reviewId: "test-discovery-789",
                            contentType: "discovery",
                            contentId: "test-discovery-original-abc"
                        )
                        dismiss()
                    }
                    
                    Button("Test Message Notification") {
                        deepLinkService.testNotificationDeepLink(
                            type: .message
                        )
                        dismiss()
                    }
                }
                
                Section("Test Interactive Elements") {
                    Text("After navigating to a deep-linked page, verify:")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("✅ Profile pictures are tappable and navigate to user profiles")
                        Text("✅ Artwork is tappable and navigates to song/album/artist details")
                        Text("✅ Like buttons work and update counts")
                        Text("✅ Comment buttons work and show comment interface")
                        Text("✅ Repost buttons work and update counts")
                        Text("✅ Share buttons work and show share sheet")
                        Text("✅ Comment replies work and navigate to comment threads")
                        Text("✅ Back navigation works properly")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
                
                Section("Test All Scenarios") {
                    Button("Run All Deep Link Tests") {
                        deepLinkService.testAllDeepLinkScenarios()
                        dismiss()
                    }
                    .foregroundColor(.blue)
                    
                    Button("Verify Interactive Elements") {
                        deepLinkService.verifyInteractiveElements()
                    }
                    .foregroundColor(.green)
                    
                    Button("Test Database Queries") {
                        Task {
                            await deepLinkService.testDatabaseQueries()
                        }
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