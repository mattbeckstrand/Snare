import SwiftUI

struct RootView: View {
    @StateObject private var authViewModel = AuthViewModel()
    @StateObject private var deepLinkService = DeepLinkService.shared
    @StateObject private var appConfig = AppConfig.shared
    @StateObject private var startupManager = StartupPerformanceManager.shared
    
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
            } else if authViewModel.isLoadingOnboarding && authViewModel.authState != .onboardingPlatformless {
                // PHASE 1 OPTIMIZATION: Show logo during startup instead of progress bar
                VStack(spacing: 30) {
                    // Logo
                    Image("logo_bw")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 120, height: 120)
                        .scaleEffect(startupManager.startupProgress > 0.5 ? 1.1 : 1.0)
                        .animation(.easeInOut(duration: 0.3), value: startupManager.startupProgress)
                    
                    // App name only
                    Text("Snare")
                        .font(.title2)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.systemBackground))
            } else {
                // If we're in the middle of a password-reset flow, keep the underlying view static to avoid flicker.
                if deepLinkService.shouldShowPasswordReset {
                    Color.clear
                } else {
                    // Any authentication errors are now displayed directly on the login screen.
                    switch authViewModel.authState {
                case .signedOut:
                    AuthView()
        .environmentObject(authViewModel)
                case .onboardingProfile:
                    ProfileCreationView()
        .environmentObject(authViewModel)
                case .onboardingPlatform:
                    MusicPlatformConnectView(context: .onboarding)
        .environmentObject(authViewModel)
        .environmentObject(MusicPlatformAuthViewModel.shared)
                case .onboardingPlatformless:
                    PlatformlessOnboardingView()
                        .environmentObject(authViewModel)
                        .environmentObject(MusicPlatformAuthViewModel.shared)
                case .onboardingNotifications:
                    NotificationPermissionView()
                        .environmentObject(authViewModel)
                case .onboardingWelcome:
                    WelcomeSlidesView { 
                        authViewModel.completeWelcomeSlides()
                    }
                case .complete:
                    ContentView()
                        .environmentObject(authViewModel)
                        .environmentObject(deepLinkService)
                default:
                    ProgressView("Loading...")
                }
            }
        }
        }
        .fullScreenCover(isPresented: $deepLinkService.shouldShowPasswordReset) {
            if let tokens = deepLinkService.passwordResetTokens,
               let accessToken = tokens["access_token"],
               let refreshToken = tokens["refresh_token"] {
                SetNewPasswordView(tokens: (accessToken: accessToken, refreshToken: refreshToken))
                    .environmentObject(authViewModel)
            }
        }
        // Allow a downward swipe anywhere to dismiss the keyboard globally.
        .dismissKeyboardOnSwipeDown()
        .onOpenURL { url in
            deepLinkService.handleURL(url)
        }
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
            if let url = activity.webpageURL {
                deepLinkService.handleURL(url)
            }
        }
        .onAppear {
            // PHASE 1 OPTIMIZATION: Start optimized startup sequence
            startupManager.startOptimizedStartup()
        }
        .onDisappear {
            // PHASE 1 OPTIMIZATION: Clean up background tasks
            startupManager.cancelBackgroundTasks()
        }
    }
}

#Preview {
    RootView()
} 
