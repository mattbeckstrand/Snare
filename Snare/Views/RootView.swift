import SwiftUI

struct RootView: View {
    @StateObject private var authViewModel = AuthViewModel()
    
    var body: some View {
        Group {
            if authViewModel.isLoadingOnboarding {
                ProgressView("Loading your account...")
            } else if let error = authViewModel.error, authViewModel.authState == .signedOut {
                VStack(spacing: 24) {
                    Text("Something went wrong")
                        .font(.title2)
                        .foregroundColor(.red)
                    Text(error)
                        .font(.body)
                        .multilineTextAlignment(.center)
                    Button("Retry") {
                        authViewModel.retryOnboarding()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding()
            } else {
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
                        .onAppear {
                            Task {
                                await ListeningHistoryService.shared.syncAllPlatforms()
                            }
                        }
                default:
                    ProgressView("Loading...")
                }
            }
        }
        .onOpenURL { url in
            if url.scheme == "snare", url.host == "callback" {
                MusicPlatformAuthViewModel.shared.handleSpotifyCallback(url: url)
            }
        }
    }
}

#Preview {
    RootView()
} 
