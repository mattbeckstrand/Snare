import SwiftUI

struct RootView: View {
    @StateObject private var authViewModel = AuthViewModel()
    @StateObject private var deepLinkService = DeepLinkService.shared
    @StateObject private var appConfig = AppConfig.shared
    
    var body: some View {
        Group {
            // Check for configuration errors first
            if !appConfig.isConfigurationValid {
                VStack(spacing: 24) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 60))
                        .foregroundColor(.red)
                    
                    Text("Configuration Error")
                        .font(.title)
                        .fontWeight(.bold)
                    
                    Text(appConfig.configurationError ?? "Unknown configuration error")
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .foregroundColor(.secondary)
                    
                    Text("Please check your app configuration and try again.")
                        .font(.caption)
                        .multilineTextAlignment(.center)
                        .foregroundColor(.secondary)
                }
                .padding()
            } else if authViewModel.isLoadingOnboarding {
                ProgressView("Loading your account...")
            } else {
                // Any authentication errors are now displayed directly on the login screen.
                switch authViewModel.authState {
                case .signedOut:
                    AuthView()
                        .environmentObject(authViewModel)
                case .onboardingPlatform:
                    MusicPlatformConnectView(context: .onboarding)
                        .environmentObject(authViewModel)
                        .environmentObject(MusicPlatformAuthViewModel.shared)
                case .onboardingProfile:
                    ProfileCreationView()
                        .environmentObject(authViewModel)
                case .complete:
                    ContentView()
                        .environmentObject(authViewModel)
                        .environmentObject(deepLinkService)
                default:
                    ProgressView("Loading...")
                }
            }
        }
        // Allow a downward swipe anywhere to dismiss the keyboard globally.
        .dismissKeyboardOnSwipeDown()
        .onOpenURL { url in
            deepLinkService.handleURL(url)
        }
    }
}

#Preview {
    RootView()
} 
