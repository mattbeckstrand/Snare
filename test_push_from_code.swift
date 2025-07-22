// Test Push Notification from Code
// Add this to any view for testing

Button("Test Push Notification") {
    Task {
        do {
            // Get current user ID
            let session = try await SupabaseService.shared.client.auth.session
            let userId = session.user.id.uuidString
            
            // Send test notification
            try await SupabaseService.shared.sendPushNotification(
                userId: userId,
                title: "Test from App",
                body: "This is a test push notification sent from the app!",
                type: "test",
                data: ["source": "app_test"],
                badge: 1
            )
            
            print("✅ Test push notification sent successfully")
        } catch {
            print("❌ Failed to send test push notification: \(error)")
        }
    }
}
.padding()
.background(Color.blue)
.foregroundColor(.white)
.cornerRadius(8) 