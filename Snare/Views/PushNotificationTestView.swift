import SwiftUI

struct PushNotificationTestView: View {
    @State private var testResults: [String] = []
    @State private var isLoading = false
    @State private var userEmail = ""
    @State private var userId = ""
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("🧪 Push Notification Testing")
                    .font(.title2)
                    .fontWeight(.bold)
                
                // User Info Section
                VStack(alignment: .leading, spacing: 10) {
                    Text("User Information")
                        .font(.headline)
                    
                    TextField("Your Email", text: $userEmail)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .autocapitalization(.none)
                    
                    if !userId.isEmpty {
                        Text("User ID: \(userId)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding()
                .background(Color.gray.opacity(0.1))
                .cornerRadius(10)
                
                // Test Buttons
                VStack(spacing: 15) {
                    // Local Notification Test
                    Button("🔔 Test Local Notification") {
                        testLocalNotification()
                    }
                    .buttonStyle(TestButtonStyle())
                    
                    // Device Token Test
                    Button("📱 Check Device Token") {
                        checkDeviceToken()
                    }
                    .buttonStyle(TestButtonStyle())
                    
                    // Push Notification Tests
                    Button("🚀 Test Push Notification") {
                        testPushNotification()
                    }
                    .buttonStyle(TestButtonStyle())
                    
                    Button("❤️ Test Like Notification") {
                        testLikeNotification()
                    }
                    .buttonStyle(TestButtonStyle())
                    
                    Button("💬 Test Comment Notification") {
                        testCommentNotification()
                    }
                    .buttonStyle(TestButtonStyle())
                    
                    Button("👥 Test Follow Notification") {
                        testFollowNotification()
                    }
                    .buttonStyle(TestButtonStyle())
                    
                    // System Status
                    Button("📊 Check System Status") {
                        checkSystemStatus()
                    }
                    .buttonStyle(TestButtonStyle())
                }
                
                // Results
                if !testResults.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Test Results")
                            .font(.headline)
                        
                        ForEach(testResults, id: \.self) { result in
                            Text(result)
                                .font(.caption)
                                .padding(.horizontal)
                        }
                    }
                    .padding()
                    .background(Color.blue.opacity(0.1))
                    .cornerRadius(10)
                }
                
                if isLoading {
                    ProgressView("Testing...")
                        .padding()
                }
            }
            .padding()
        }
        .navigationTitle("Push Notification Tests")
        .navigationBarTitleDisplayMode(.inline)
    }
    
    // MARK: - Test Methods
    
    private func testLocalNotification() {
        addResult("🔔 Testing local notification...")
        PushNotificationService.shared.sendTestNotification()
        addResult("✅ Local notification test completed")
    }
    
    private func checkDeviceToken() {
        addResult("📱 Checking device token registration...")
        
        // Check if app is registered for remote notifications
        let isRegistered = UIApplication.shared.isRegisteredForRemoteNotifications
        addResult("📱 App registered for remote notifications: \(isRegistered)")
        
        // Check notification authorization status
        Task {
            let settings = await PushNotificationService.shared.notificationCenter.notificationSettings()
            await MainActor.run {
                addResult("📱 Authorization status: \(settings.authorizationStatus.rawValue)")
                addResult("📱 Alert setting: \(settings.alertSetting.rawValue)")
                addResult("📱 Badge setting: \(settings.badgeSetting.rawValue)")
                addResult("📱 Sound setting: \(settings.soundSetting.rawValue)")
            }
        }
    }
    
    private func testPushNotification() {
        addResult("🚀 Testing push notification...")
        isLoading = true
        
        Task {
            do {
                let session = try await SupabaseService.shared.client.auth.session
                let userId = session.user.id.uuidString
                
                await MainActor.run {
                    self.userId = userId
                    addResult("🚀 User ID: \(userId)")
                }
                
                try await SupabaseService.shared.sendPushNotification(
                    userId: userId,
                    title: "🧪 Test Push Notification",
                    body: "This is a test push notification from the app!",
                    type: "test",
                    data: ["source": "swift_test", "timestamp": Date().timeIntervalSince1970],
                    badge: 1
                )
                
                await MainActor.run {
                    addResult("✅ Push notification sent successfully")
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    addResult("❌ Failed to send push notification: \(error.localizedDescription)")
                    isLoading = false
                }
            }
        }
    }
    
    private func testLikeNotification() {
        addResult("❤️ Testing like notification...")
        isLoading = true
        
        Task {
            do {
                let session = try await SupabaseService.shared.client.auth.session
                let userId = session.user.id.uuidString
                
                try await SupabaseService.shared.sendPushNotification(
                    userId: userId,
                    title: "❤️ New Like",
                    body: "Someone liked your review!",
                    type: "like",
                    data: [
                        "type": "like",
                        "contentType": "review",
                        "contentId": "test-review-123",
                        "likerName": "Test User"
                    ],
                    badge: 2
                )
                
                await MainActor.run {
                    addResult("✅ Like notification sent successfully")
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    addResult("❌ Failed to send like notification: \(error.localizedDescription)")
                    isLoading = false
                }
            }
        }
    }
    
    private func testCommentNotification() {
        addResult("💬 Testing comment notification...")
        isLoading = true
        
        Task {
            do {
                let session = try await SupabaseService.shared.client.auth.session
                let userId = session.user.id.uuidString
                
                try await SupabaseService.shared.sendPushNotification(
                    userId: userId,
                    title: "💬 New Comment",
                    body: "Someone commented on your review!",
                    type: "comment",
                    data: [
                        "type": "comment",
                        "contentType": "review",
                        "contentId": "test-review-123",
                        "commenterName": "Test Commenter"
                    ],
                    badge: 3
                )
                
                await MainActor.run {
                    addResult("✅ Comment notification sent successfully")
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    addResult("❌ Failed to send comment notification: \(error.localizedDescription)")
                    isLoading = false
                }
            }
        }
    }
    
    private func testFollowNotification() {
        addResult("👥 Testing follow notification...")
        isLoading = true
        
        Task {
            do {
                let session = try await SupabaseService.shared.client.auth.session
                let userId = session.user.id.uuidString
                
                try await SupabaseService.shared.sendPushNotification(
                    userId: userId,
                    title: "👥 New Follower",
                    body: "Someone started following you!",
                    type: "follow",
                    data: [
                        "type": "follow",
                        "followerName": "Test Follower"
                    ],
                    badge: 4
                )
                
                await MainActor.run {
                    addResult("✅ Follow notification sent successfully")
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    addResult("❌ Failed to send follow notification: \(error.localizedDescription)")
                    isLoading = false
                }
            }
        }
    }
    
    private func checkSystemStatus() {
        addResult("📊 Checking system status...")
        
        // Check notification service status
        let isAuthorized = PushNotificationService.shared.isAuthorized
        addResult("📊 Notification service authorized: \(isAuthorized)")
        
        // Check app badge
        let badgeCount = UIApplication.shared.applicationIconBadgeNumber
        addResult("📊 Current badge count: \(badgeCount)")
        
        // Check app state
        let appState = UIApplication.shared.applicationState.rawValue
        addResult("📊 App state: \(appState)")
        
        // Check if user is authenticated
        Task {
            do {
                let session = try await SupabaseService.shared.client.auth.session
                await MainActor.run {
                    addResult("📊 User authenticated: ✅ (\(session.user.email ?? "No email"))")
                }
            } catch {
                await MainActor.run {
                    addResult("📊 User authenticated: ❌ (\(error.localizedDescription))")
                }
            }
        }
    }
    
    private func addResult(_ result: String) {
        testResults.append("\(Date().formatted(date: .omitted, time: .standard)): \(result)")
    }
}

// Custom button style for test buttons
struct TestButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity)
            .padding()
            .background(Color.blue)
            .foregroundColor(.white)
            .cornerRadius(10)
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}

#Preview {
    NavigationView {
        PushNotificationTestView()
    }
} 