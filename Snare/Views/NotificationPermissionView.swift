import SwiftUI
import UserNotifications

struct NotificationPermissionView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @StateObject private var pushNotificationService = PushNotificationService.shared
    @State private var isRequestingPermission = false
    
    var body: some View {
        ZStack {
            Color(.systemGroupedBackground).ignoresSafeArea()
            
            VStack {
                Spacer()
                
                content
                
                Spacer()
                
                actionButtons
            }
            .padding(30)
        }
    }
    
    private var content: some View {
        VStack(spacing: 20) {
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 80))
                .foregroundColor(.accentColor)
                .symbolRenderingMode(.hierarchical)
            
            Text("Turn on Notifications")
                .font(.largeTitle)
                .fontWeight(.bold)
                .multilineTextAlignment(.center)
            
            Text("Get updates on new likes, comments, and other activity from your friends.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
    }
    
    private var actionButtons: some View {
        VStack(spacing: 16) {
            Button(action: {
                Task { await requestNotificationPermission() }
            }) {
                HStack {
                    if isRequestingPermission {
                        ProgressView().tint(.white)
                    } else {
                        Text("Enable Notifications")
                    }
                }
                .fontWeight(.bold)
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.accentColor)
                .cornerRadius(16)
            }
            .disabled(isRequestingPermission)
            
            Button(action: skipNotifications) {
                Text("Maybe Later")
                    .fontWeight(.semibold)
                    .foregroundColor(.secondary)
            }
            .disabled(isRequestingPermission)
        }
    }
    
    private func requestNotificationPermission() async {
        isRequestingPermission = true
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .badge, .sound])
            if granted {
                // Permissions granted
            } else {
                // Permissions denied
            }
        } catch {
            // Handle error
        }
        
        // Complete onboarding regardless of permission status
        await authViewModel.completeOnboarding()
    }
    
    private func skipNotifications() {
        Task {
            await authViewModel.completeOnboarding()
        }
    }
}

#Preview {
    NotificationPermissionView()
        .environmentObject(AuthViewModel())
}
