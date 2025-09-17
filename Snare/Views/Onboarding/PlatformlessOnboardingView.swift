import SwiftUI

@available(*, deprecated, message: "Deprecated by new onboarding flow")
struct PlatformlessOnboardingView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var platformAuthViewModel: MusicPlatformAuthViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedPlatform: String? = nil
    
    var body: some View {
        ZStack {
            MonochromeBackground()
            
            VStack(spacing: 30) {
                BrandLogoView(size: 80)
                
                VStack(spacing: 16) {
                    Text("Other Integrations Coming Soon")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(colorScheme == .light ? .black : .white)
                        .multilineTextAlignment(.center)
                    
                    Text("Create your profile now to review music and explore the app. For the best experience, consider connecting with Apple Music.")
                        .appTextStyle(.body)
                        .foregroundColor(colorScheme == .light ? Color.black.opacity(0.7) : Color.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                
                // Platform Preference Buttons
                VStack(spacing: 12) {
                    // New: Spotify connect button
                    Button(action: {
                        Task {
                            do {
                                try await platformAuthViewModel.signInWithSpotify()
                            } catch {
                                // Ignore error here; Spotify flow continues via callback handler
                            }
                        }
                    }) {
                        HStack {
                            Image(systemName: "spotify")
                                .foregroundColor(.white)
                            Text("Connect Spotify")
                                .fontWeight(.bold)
                                .foregroundColor(.white)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.green)
                        .cornerRadius(10)
                    }
                    .onReceive(platformAuthViewModel.$isSpotifyAuthorized) { isAuthorized in
                        if isAuthorized {
                            Task {
                                await authViewModel.setProviderAndContinue("spotify")
                                await authViewModel.didConnectPlatform()
                            }
                        }
                    }
                    
                    platformButton(name: "YouTube Music", platformKey: "youtube_music")
                    platformButton(name: "Other", platformKey: "other")
                }
                .padding(.horizontal, 30)
                
                Button(action: {
                    
                    authViewModel.continueAsPlatformlessUser(preferredPlatform: selectedPlatform)
                }) {
                    Text("Create Profile")
                        .font(.headline)
                        .foregroundColor(colorScheme == .light ? .white : .black)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(colorScheme == .light ? Color.black : Color.white)
                        .cornerRadius(10)
                }
                .padding(.horizontal, 30)
                
                Button(action: {
                    authViewModel.authState = .onboardingPlatform
                }) {
                    Text("Back to Music Selection")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.top, 8)
                
                Spacer()
            }
            .padding(.top, 60)
        }
    }
    
    @ViewBuilder
    private func platformButton(name: String, platformKey: String) -> some View {
        Button(action: {
            
            if selectedPlatform == platformKey {
                
                selectedPlatform = nil // Deselect if tapped again
            } else {
                
                selectedPlatform = platformKey
            }
            
        }) {
            HStack {
                Text(name)
                    .font(.headline)
                Spacer()
                if selectedPlatform == platformKey {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.accentColor)
                }
            }
            .padding()
            .foregroundColor(colorScheme == .light ? .black : .white)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(
                        selectedPlatform == platformKey
                        ? (colorScheme == .light ? Color.black.opacity(0.08) : Color.white.opacity(0.12))
                        : (colorScheme == .light ? Color.black.opacity(0.04) : Color.white.opacity(0.06))
                    )
            )
        }
    }
}

#Preview {
    PlatformlessOnboardingView()
        .environmentObject(AuthViewModel())
}