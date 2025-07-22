// Test code to manually trigger push notification registration
// Add this to a view or call it from somewhere in your app

import SwiftUI

struct PushNotificationTestView: View {
    var body: some View {
        VStack {
            Button("Test Push Notification Registration") {
                Task {
                    await testPushNotificationRegistration()
                }
            }
            .padding()
            .background(Color.blue)
            .foregroundColor(.white)
            .cornerRadius(8)
        }
    }
    
    func testPushNotificationRegistration() async {
        print("🧪 [Test] Starting manual push notification test...")
        
        // First unregister
        UIApplication.shared.unregisterForRemoteNotifications()
        print("🧪 [Test] Unregistered from remote notifications")
        
        // Wait a moment
        try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
        
        // Then register again
        UIApplication.shared.registerForRemoteNotifications()
        print("🧪 [Test] Re-registered for remote notifications")
        
        // Check status
        let isRegistered = UIApplication.shared.isRegisteredForRemoteNotifications
        print("🧪 [Test] App registered for remote notifications: \(isRegistered)")
    }
}

// Usage: Add this view to your app temporarily for testing
// PushNotificationTestView() 