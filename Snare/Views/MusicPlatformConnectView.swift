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
            Color.white.ignoresSafeArea()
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
                    .foregroundColor(.black)
                Text("To get started, connect your Spotify or Apple Music account.")
                    .font(.title3)
                    .foregroundColor(.black.opacity(0.7))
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
                                .foregroundColor(.black)
                            Text("Connect Spotify")
                                .fontWeight(.semibold)
                                .foregroundColor(.black)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.black, lineWidth: 2)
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
                                .foregroundColor(.black)
                            Text("Connect Apple Music")
                                .fontWeight(.semibold)
                                .foregroundColor(.black)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.black, lineWidth: 2)
                        )
                    }
                    .padding(.horizontal)
                    .disabled(isConnecting)
                }

                if isConnecting {
                    ProgressView("Connecting...")
                        .progressViewStyle(CircularProgressViewStyle(tint: .black))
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
        
        do {
            let url = try await SpotifyAuthService.shared.getAuthorizationURL()
            self.spotifyAuthURL = url
            self.showingSpotifyAuth = true
        } catch {
            self.errorMessage = "Could not get Spotify authorization URL."
            self.isConnecting = false
        }
    }
    
    private func handleSuccessfulConnection(platform: String) async {
        isConnecting = false
        print("[Debug] Handling successful connection for \(platform)")
        
        // Save platform connection to database
        do {
            if let userId = AuthService.shared.session?.user.id {
                switch platform.lowercased() {
                case "apple_music":
                    try await PlatformConnectionService.shared.createOrUpdateAppleMusicConnection(userId: userId)
                    print("[Debug] Successfully saved Apple Music platform connection to database")
                case "spotify":
                    // Spotify connections are handled by SpotifyAuthService.saveTokens()
                    print("[Debug] Spotify connection already saved via SpotifyAuthService")
                default:
                    print("[Debug] Unknown platform: \(platform)")
                }
            } else {
                print("[Debug] Warning: No user session found, cannot save platform connection")
            }
        } catch {
            print("[Debug] Error saving platform connection for \(platform): \(error)")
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
            print("[Debug] Triggering data sync...")
            await ListeningHistoryService.shared.syncAllPlatforms()
            print("[Debug] Data sync finished.")
        }
    }
}

#Preview {
    MusicPlatformConnectView(context: .onboarding)
        .environmentObject(MusicPlatformAuthViewModel.shared)
        .environmentObject(AuthViewModel())
} 
