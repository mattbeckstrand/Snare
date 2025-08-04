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
            Color(.systemGroupedBackground).ignoresSafeArea()
            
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
            Image(systemName: "music.note.list")
                .font(.system(size: 80))
                .foregroundColor(.accentColor)
                .symbolRenderingMode(.hierarchical)
            
            Text("Connect a Music Platform")
                .font(.largeTitle)
                .fontWeight(.bold)
                .multilineTextAlignment(.center)
            
            Text("Connect your Spotify or Apple Music account to import your listening history and get personalized recommendations.")
                .font(.body)
                .foregroundColor(.secondary)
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
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "applelogo")
                            .foregroundColor(.white)
                        Text("Connect Apple Music")
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.accentColor)
                .cornerRadius(16)
            }
            .disabled(isConnecting)
            
            // Spotify Button (Secondary)
            Button(action: {
                Task {
                    await connectToSpotify()
                }
            }) {
                HStack {
                    Image(systemName: "music.note")
                        .foregroundColor(.primary)
                    Text("Connect Spotify")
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
