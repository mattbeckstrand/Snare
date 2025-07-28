import SwiftUI

struct PushNotificationTestView: View {
    @StateObject private var pushNotificationService = PushNotificationService.shared
    @State private var isLoading = false
    @State private var testResults: [String] = []
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // Status Section
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Push Notification Status")
                            .font(.headline)
                        
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Authorization: \(pushNotificationService.getNotificationStatusDescription())")
                            Text("Device Token: \(pushNotificationService.deviceToken?.prefix(20).description ?? "None")...")
                            Text("Is Authorized: \(pushNotificationService.isAuthorized ? "Yes" : "No")")
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                    }
                    .padding()
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(10)
                    
                    // Test Buttons
                    VStack(spacing: 15) {
                        Button("Test Notification to Current User") {
                            testCurrentUserNotification()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isLoading)
                        
                        Button("Test Edge Function Directly") {
                            testEdgeFunction()
                        }
                        .buttonStyle(.bordered)
                        .disabled(isLoading)
                        
                        Button("Request Full Authorization") {
                            requestFullAuthorization()
                        }
                        .buttonStyle(.bordered)
                        .disabled(isLoading)
                        
                        Button("Send Local Test Notification") {
                            sendLocalTestNotification()
                        }
                        .buttonStyle(.bordered)
                        .disabled(isLoading)
                        
                        Button("Check Device Token Registration") {
                            checkDeviceTokenRegistration()
                        }
                        .buttonStyle(.bordered)
                        .disabled(isLoading)
                    }
                    
                    // Results
                    if !testResults.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Test Results")
                                .font(.headline)
                            
                            ForEach(testResults, id: \.self) { result in
                                Text(result)
                                    .font(.caption)
                                    .padding(.vertical, 2)
                            }
                        }
                        .padding()
                        .background(Color.blue.opacity(0.1))
                        .cornerRadius(10)
                    }
                    
                    Spacer()
                }
                .padding()
            }
            .navigationTitle("Push Notification Test")
            .overlay(
                Group {
                    if isLoading {
                        ProgressView("Testing...")
                            .padding()
                            .background(Color.white)
                            .cornerRadius(10)
                            .shadow(radius: 5)
                    }
                }
            )
        }
    }
    
    private func testCurrentUserNotification() {
        isLoading = true
        addResult("🧪 Testing notification to current user...")
        
        Task {
            await pushNotificationService.testPushNotificationToCurrentUser()
            
            await MainActor.run {
                isLoading = false
                addResult("✅ Test completed - check logs for details")
            }
        }
    }
    
    private func testEdgeFunction() {
        isLoading = true
        addResult("🧪 Testing edge function directly...")
        
        Task {
            await pushNotificationService.testEdgeFunction()
            
            await MainActor.run {
                isLoading = false
                addResult("✅ Edge function test completed - check logs for details")
            }
        }
    }
    
    private func requestFullAuthorization() {
        isLoading = true
        addResult("🔔 Requesting full authorization...")
        
        Task {
            let granted = await pushNotificationService.requestFullAuthorization()
            
            await MainActor.run {
                isLoading = false
                addResult("✅ Full authorization result: \(granted ? "Granted" : "Denied")")
            }
        }
    }
    
    private func sendLocalTestNotification() {
        addResult("🔔 Sending local test notification...")
        
        pushNotificationService.scheduleLocalNotification(
            title: "Local Test",
            body: "This is a local test notification",
            category: "DEFAULT",
            userInfo: ["type": "local_test"],
            timeInterval: 1
        )
        
        addResult("✅ Local notification scheduled")
    }
    
    private func checkDeviceTokenRegistration() {
        isLoading = true
        addResult("🔍 Checking device token registration...")
        
        Task {
            await pushNotificationService.checkDeviceTokenRegistration()
            
            await MainActor.run {
                isLoading = false
                addResult("✅ Device token check completed - check logs for details")
            }
        }
    }
    
    private func addResult(_ result: String) {
        testResults.insert("\(Date().formatted(date: .omitted, time: .standard)): \(result)", at: 0)
        
        // Keep only last 10 results
        if testResults.count > 10 {
            testResults = Array(testResults.prefix(10))
        }
    }
}

#Preview {
    PushNotificationTestView()
} 