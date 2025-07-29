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
    
    // Spotify-specific state
    @State private var spotifyAuthURL: URL? = nil
    @State private var showingSpotifyAuth: Bool = false

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            VStack(spacing: 32) {
                // App logo or header
                Image("logo_bw")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 100, height: 100)
                    .padding(.top, 40)
                Text("Connect a Music Platform")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .foregroundColor(.primary)
                Text("To get started, connect your Spotify or Apple Music account.")
                    .font(.title3)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                Spacer()
                VStack(spacing: 20) {
                    // Spotify Button
                    Button(action: {
                        Task {
                            await connectToSpotify()
                        }
                    }) {
                        HStack {
                            Image(systemName: "music.note") // Replace with Spotify logo if available
                                .foregroundColor(.primary)
                            Text("Connect Spotify")
                                .fontWeight(.semibold)
                                .foregroundColor(.primary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.primary, lineWidth: 2)
                        )
                    }
                    .padding(.horizontal)
                    .disabled(isConnecting)

                    // Apple Music Button
                    Button(action: {
                        Task {
                            await connectToAppleMusic()
                        }
                    }) {
                        HStack {
                            Image(systemName: "applelogo")
                                .foregroundColor(.primary)
                            Text("Connect Apple Music")
                                .fontWeight(.semibold)
                                .foregroundColor(.primary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.primary, lineWidth: 2)
                        )
                    }
                    .padding(.horizontal)
                    .disabled(isConnecting)
                }

                if isConnecting {
                    ProgressView("Connecting...")
                        .progressViewStyle(CircularProgressViewStyle(tint: .primary))
                        .padding()
                }

                if let errorMessage = errorMessage {
                    Text(errorMessage)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Spacer()
            }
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
            if isAuthorized && showingSpotifyAuth {
                showingSpotifyAuth = false
                Task {
                    await handleSuccessfulConnection(platform: "spotify")
                }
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

    private func connectToSpotify() async {
        isConnecting = true
        errorMessage = nil
        
        let result = await SpotifyAuthService.shared.authorize()
        
        switch result {
        case .fullAccess:
            // OAuth flow started, user will be redirected to Safari
            // The connection will be handled by the existing callback logic
            break
        case .waitlisted:
            // Show waitlist sheet
            viewModel.showSpotifyWaitlist = true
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
