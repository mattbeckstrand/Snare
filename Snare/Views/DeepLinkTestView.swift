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
                        Text("Follow URL:")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text(deepLinkService.generateTestURL(type: .follow, followerId: "550e8400-e29b-41d4-a716-446655440000").absoluteString)
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                    .padding(.vertical, 4)
                }
                
                Section("Instructions") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("1. Tap a test button above")
                        Text("2. The app should navigate to the appropriate destination")
                        Text("3. Check the console for debug logs")
                        Text("4. You can also test by pasting URLs in Safari")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
            .navigationTitle("Deep Link Testing")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("Done") { dismiss() })
        }
    }
}

#Preview {
    DeepLinkTestView()
        .environmentObject(DeepLinkService.shared)
} 