import SwiftUI
import UserNotifications

struct NotificationPermissionView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @StateObject private var pushNotificationService = PushNotificationService.shared
    @State private var isRequestingPermission = false
    @Environment(\.colorScheme) private var colorScheme
    
    var body: some View {
        ZStack {
            MonochromeBackground()
            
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
            BrandLogoView(size: 96)
            
            Text("Turn on Notifications")
                .font(.largeTitle)
                .fontWeight(.bold)
                .multilineTextAlignment(.center)
                .foregroundColor(colorScheme == .light ? .black : .white)

            Text("Get updates on new likes, comments, and other activity from your friends.")
                .font(.body)
                .foregroundColor(colorScheme == .light ? Color.black.opacity(0.7) : Color.white.opacity(0.7))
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
                        ProgressView().tint(colorScheme == .light ? .white : .black)
                    } else {
                        Text("Enable Notifications")
                    }
                }
                .fontWeight(.bold)
                .foregroundColor(colorScheme == .light ? .white : .black)
                .frame(maxWidth: .infinity)
                .padding()
                .background(colorScheme == .light ? Color.black : Color.white)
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
