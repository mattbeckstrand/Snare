import SwiftUI

struct DeepLinkTestView: View {
    @EnvironmentObject var deepLinkService: DeepLinkService
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            List {
                Section("Test Navigation") {
                    Button("Test Review Navigation") {
                        deepLinkService.activeReview = ("test-review-123", nil)
                        deepLinkService.shouldNavigate = true
                        dismiss()
                    }
                    
                    Button("Test Discovery Navigation") {
                        deepLinkService.activeDiscovery = ("test-discovery-456", nil)
                        deepLinkService.shouldNavigate = true
                        dismiss()
                    }
                    
                    Button("Test Profile Navigation") {
                        deepLinkService.activeProfileID = UUID(uuidString: "test-follower-123")
                        deepLinkService.shouldNavigate = true
                        dismiss()
                    }
                    
                    Button("Test Comment Navigation") {
                        deepLinkService.activeComment = (UUID(uuidString: "test-comment-789") ?? UUID(), .review(id: "test-review-456"))
                        deepLinkService.shouldNavigate = true
                        dismiss()
                    }
                    
                    Button("Test Notification Deep Link") {
                        // Simulate notification data that would come from a push notification
                        let notificationData: [String: Any] = [
                            "notification_id": "test-notification-123",
                            "type": "like",
                            "target": "review_detail",
                            "review_id": "test-review-789",
                            "actor_id": "test-user-456"
                        ]
                        deepLinkService.navigateToNotification(notificationData)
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
                
                Section("Test Utilities") {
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