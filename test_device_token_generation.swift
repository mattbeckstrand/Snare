import Foundation
import SwiftUI

// Simple test to verify device token generation
// Add this to your app temporarily to debug

struct DeviceTokenTestView: View {
    @State private var deviceToken: String = "No token"
    @State private var isRegistered: Bool = false
    @State private var authStatus: String = "Unknown"
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Device Token Test")
                .font(.title)
            
            VStack(alignment: .leading, spacing: 10) {
                Text("Device Token: \(deviceToken)")
                    .font(.caption)
                    .padding()
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(8)
                
                Text("Registered for Remote Notifications: \(isRegistered ? "Yes" : "No")")
                
                Text("Authorization Status: \(authStatus)")
            }
            
            Button("Check Status") {
                checkDeviceTokenStatus()
            }
            .buttonStyle(.borderedProminent)
            
            Button("Request Permissions") {
                requestPermissions()
            }
            .buttonStyle(.bordered)
            
            Button("Register Device Token") {
                registerDeviceToken()
            }
            .buttonStyle(.bordered)
        }
        .padding()
        .onAppear {
            checkDeviceTokenStatus()
        }
    }
    
    private func checkDeviceTokenStatus() {
        // Check if registered for remote notifications
        isRegistered = UIApplication.shared.isRegisteredForRemoteNotifications
        
        // Check authorization status
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                switch settings.authorizationStatus {
                case .authorized:
                    authStatus = "Authorized"
                case .denied:
                    authStatus = "Denied"
                case .notDetermined:
                    authStatus = "Not Determined"
                case .provisional:
                    authStatus = "Provisional"
                case .ephemeral:
                    authStatus = "Ephemeral"
                @unknown default:
                    authStatus = "Unknown"
                }
            }
        }
        
        // Check if we have a stored device token
        if let token = PushNotificationService.shared.deviceToken {
            deviceToken = String(token.prefix(20)) + "..."
        } else {
            deviceToken = "No token stored"
        }
    }
    
    private func requestPermissions() {
        Task {
            let granted = await PushNotificationService.shared.requestAuthorization()
            await MainActor.run {
                authStatus = granted ? "Authorized" : "Denied"
                checkDeviceTokenStatus()
            }
        }
    }
    
    private func registerDeviceToken() {
        Task {
            await PushNotificationService.shared.registerDeviceTokenIfNeeded()
            await MainActor.run {
                checkDeviceTokenStatus()
            }
        }
    }
}

// Add this to your main app temporarily for testing
// In SnareApp.swift, add this to the body:
// DeviceTokenTestView() 