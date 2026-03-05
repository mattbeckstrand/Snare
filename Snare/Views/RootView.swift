import SwiftUI

struct RootView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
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
            } else if authViewModel.isLoadingOnboarding {
                // PHASE 1 OPTIMIZATION: Show logo during startup instead of progress bar
                ZStack {
                    AppColors.background.ignoresSafeArea()
                    BrandLogoView(size: 120)
                        .scaleEffect(startupManager.startupProgress > 0.5 ? 1.06 : 1.0)
                        .animation(.snareNavigation, value: startupManager.startupProgress)
                        .offset(y: -24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // If we're in the middle of a password-reset flow, keep the underlying view static to avoid flicker.
                if deepLinkService.shouldShowPasswordReset {
                    AppColors.background.ignoresSafeArea()
                } else {
                    // Any authentication errors are now displayed directly on the login screen.
                    ZStack {
                        switch authViewModel.authState {
                        case .signedOut:
                            AuthView()
                                .environmentObject(authViewModel)
                                .transition(.snareOnboardingForward)
                        case .onboardingProfile:
                            VStack(spacing: 0) {
                                OnboardingProgressDots(currentStep: 1, totalSteps: 4)
                                ProfileCreationView()
                                    .environmentObject(authViewModel)
                            }
                            .transition(.snareOnboardingForward)
                        case .onboardingPlatform:
                            VStack(spacing: 0) {
                                OnboardingProgressDots(currentStep: 2, totalSteps: 4)
                                MusicPlatformConnectView(context: .onboarding)
                                    .environmentObject(MusicPlatformAuthViewModel.shared)
                            }
                            .transition(.snareOnboardingForward)
                        case .onboardingNotifications:
                            VStack(spacing: 0) {
                                OnboardingProgressDots(currentStep: 3, totalSteps: 4)
                                GenrePickerView()
                                    .environmentObject(authViewModel)
                            }
                            .transition(.snareOnboardingForward)
                        case .onboardingWelcome:
                            VStack(spacing: 0) {
                                OnboardingProgressDots(currentStep: 4, totalSteps: 4)
                                AlbumPickerView()
                                    .environmentObject(authViewModel)
                            }
                            .transition(.snareOnboardingForward)
                        case .complete:
                            ZStack {
                                AppColors.background.ignoresSafeArea()
                                ContentView()
                                    .background(Color.clear)
                            }
                            .environmentObject(authViewModel)
                            .environmentObject(deepLinkService)
                            .transition(.opacity)
                        }
                    }
                    .animation(.snareOnboardingTransition, value: authViewModel.authState)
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
