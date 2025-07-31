import SwiftUI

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
        let granted = await pushNotificationService.requestFullAuthorization()
        
        await MainActor.run {
            if granted {
                print("✅ Notifications enabled, completing onboarding.")
            } else {
                print("❌ Notifications denied, completing onboarding anyway.")
            }
            authViewModel.completeOnboarding()
        }
    }
    
    private func skipNotifications() {
        print("⏭️ User skipped notifications, completing onboarding.")
        authViewModel.completeOnboarding()
    }
}

#Preview {
    NotificationPermissionView()
        .environmentObject(AuthViewModel())
}
