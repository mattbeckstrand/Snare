import SwiftUI
import Combine
import MusicKit

struct MusicPlatformConnectView: View {
    enum ConnectContext {
        case onboarding
        case profile
    }
    
    let context: ConnectContext
    var onConnection: (() -> Void)? = nil
    
    @EnvironmentObject var viewModel: MusicPlatformAuthViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isConnecting = false
    @State private var errorMessage: String?
    @Environment(\.colorScheme) private var colorScheme
    
    // Spotify-specific state
    @State private var spotifyAuthURL: URL? = nil
    @State private var showingSpotifyAuth: Bool = false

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
        .sheet(isPresented: $showingSpotifyAuth) {
            if let url = spotifyAuthURL {
                SafariView(url: url)
                    .ignoresSafeArea()
            }
        }
        .sheet(isPresented: $viewModel.showSpotifyWaitlist) {
            SpotifyWaitlistView(authViewModel: viewModel)
        }
        .onReceive(viewModel.$isSpotifyAuthorized) { isAuthorized in
            if isAuthorized {
                // Dismiss any showing auth sheet (in case it was used)
                if showingSpotifyAuth {
                    showingSpotifyAuth = false
                }
                Task {
                    await handleSuccessfulConnection(platform: "spotify")
                }
            }
        }
        .onReceive(viewModel.$error) { error in
            if let error = error {
                errorMessage = error
                isConnecting = false
                // Clear the error from the view model after displaying it
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    viewModel.error = nil
                }
            }
        }
    }
    
    private var content: some View {
        VStack(spacing: 20) {
            BrandLogoView(size: 96)
            
            Text("Connect a Music Platform")
                .font(.largeTitle)
                .fontWeight(.bold)
                .multilineTextAlignment(.center)
            
            Text("Connect your Apple Music account to import your listening history and get personalized recommendations.")
                .font(.body)
                .foregroundColor(colorScheme == .light ? Color.black.opacity(0.7) : Color.white.opacity(0.7))
                .multilineTextAlignment(.center)
        }
    }
    
    private var actionButtons: some View {
        VStack(spacing: 16) {
            // Apple Music Button (Primary)
            Button(action: {
                Task {
                    await connectToAppleMusic()
                }
            }) {
                HStack {
                    if isConnecting {
                        ProgressView().tint(colorScheme == .light ? .white : .black)
                    } else {
                        Image(systemName: "applelogo")
                            .foregroundColor(colorScheme == .light ? .white : .black)
                        Text("Connect Apple Music")
                            .fontWeight(.bold)
                            .foregroundColor(colorScheme == .light ? .white : .black)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(colorScheme == .light ? Color.black : Color.white)
                .cornerRadius(16)
            }
            .disabled(isConnecting)
            
            // "Other" button instead of Spotify
            Button(action: {
                authViewModel.authState = .onboardingPlatformless
            }) {
                HStack {
                    Image(systemName: "person.crop.circle.badge.questionmark")
                        .foregroundColor(.primary)
                    Text("Other")
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.primary, lineWidth: 2)
                )
            }
            .disabled(isConnecting)
            
            // Skip Button
            Button(action: {
                switch context {
                case .onboarding:
                    Task {
                        await authViewModel.didConnectPlatform()
                    }
                case .profile:
                    onConnection?()
                    dismiss()
                }
            }) {
                Text("Skip for Now")
                    .fontWeight(.semibold)
                    .foregroundColor(.secondary)
            }
            .disabled(isConnecting)
            
            if let errorMessage = errorMessage {
                Text(errorMessage)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
                    .font(.callout)
            }
        }
    }

    private func connectToAppleMusic() async {
        isConnecting = true
        errorMessage = nil
        do {
            try await viewModel.signInWithAppleMusic()
            await handleSuccessfulConnection(platform: "apple_music")
        } catch {
            errorMessage = error.localizedDescription
        }
        isConnecting = false
    }

    private func handleSuccessfulConnection(platform: String) async {
        isConnecting = false

        
        // Save platform connection to database
        do {
            if let userId = AuthService.shared.session?.user.id {
                switch platform.lowercased() {
                case "apple_music":
                    try await PlatformConnectionService.shared.createOrUpdateAppleMusicConnection(userId: userId)
    
                                  case "spotify":
                      // Spotify connections are handled by SpotifyAuthService.saveTokens()
                      break
                  default:
                      break
                  }
            } else {

            }
        } catch {

            // Don't fail the entire flow if database save fails
        }
        
        switch context {
        case .onboarding:
            Task {
                await authViewModel.setProviderAndContinue(platform)
                await authViewModel.didConnectPlatform()
            }
        case .profile:
            onConnection?()
            dismiss()
        }
        
        // Always trigger a sync after successful connection
        Task {
            if context == .onboarding {
                // Use platform-specific onboarding sync to pull exactly 30 tracks from the connected platform only
                await ListeningHistoryService.shared.syncOnboardingTracksForPlatform(platform)
            } else {
                // Use regular sync for existing users
                await ListeningHistoryService.shared.syncAllPlatforms()
            }
        }
    }
}

#Preview {
    MusicPlatformConnectView(context: .onboarding)
        .environmentObject(MusicPlatformAuthViewModel.shared)
        .environmentObject(AuthViewModel())
} 
