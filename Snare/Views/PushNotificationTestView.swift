import SwiftUI

struct PushNotificationTestView: View {
    @StateObject private var pushService = PushNotificationService.shared
    @State private var isTesting = false
    @State private var testResult: String = ""
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Push Notification Testing")
                .font(.title2)
                .fontWeight(.bold)
            
            VStack(alignment: .leading, spacing: 10) {
                Text("Status: \(pushService.getNotificationStatusDescription())")
                    .foregroundColor(pushService.isAuthorized ? .green : .red)
                
                Text("Authorization: \(pushService.authorizationStatus.rawValue)")
                    .font(.caption)
            }
            .padding()
            .background(Color.gray.opacity(0.1))
            .cornerRadius(8)
            
            VStack(spacing: 15) {
                Button("Test Local Notification") {
                    pushService.sendTestNotification()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!pushService.isAuthorized)
                
                Button("Test Edge Function") {
                    Task {
                        await testEdgeFunction()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isTesting)
                
                Button("Register Device Token") {
                    Task {
                        await registerDeviceToken()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isTesting)
                
                if isTesting {
                    ProgressView("Testing...")
                }
                
                if !testResult.isEmpty {
                    Text(testResult)
                        .padding()
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(8)
                }
            }
            
            Spacer()
        }
        .padding()
    }
    
    private func testEdgeFunction() async {
        isTesting = true
        testResult = ""
        
        do {
            await pushService.testEdgeFunction()
            await MainActor.run {
                testResult = "✅ Edge function test completed. Check console logs for details."
            }
        } catch {
            await MainActor.run {
                testResult = "❌ Edge function test failed: \(error.localizedDescription)"
            }
        }
        
        await MainActor.run {
            isTesting = false
        }
    }
    
    private func registerDeviceToken() async {
        isTesting = true
        testResult = ""
        
        do {
            // Force re-registration of device token
            let granted = await pushService.requestAuthorization()
            
            await MainActor.run {
                if granted {
                    testResult = "✅ Device token registration triggered. Check console logs for token details."
                } else {
                    testResult = "❌ Failed to get notification permissions"
                }
            }
        } catch {
            await MainActor.run {
                testResult = "❌ Device token registration failed: \(error.localizedDescription)"
            }
        }
        
        await MainActor.run {
            isTesting = false
        }
    }
}

#Preview {
    PushNotificationTestView()
} 