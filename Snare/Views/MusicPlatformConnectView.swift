import SwiftUI
import Combine
import MusicKit

struct MusicPlatformConnectView: View {
    @EnvironmentObject var viewModel: MusicPlatformAuthViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isSyncing = false
    @State private var syncResult: String?
    @State private var showError = false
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
                    Button(action: {
                        isSyncing = true
                        syncResult = nil
                        viewModel.connectSpotify()
                    }) {
                        HStack {
                            Image(systemName: "music.note")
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
                    .disabled(isSyncing)
                    Button(action: {
                        isSyncing = true
                        syncResult = nil
                        viewModel.connectAppleMusic()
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
                    .disabled(isSyncing)
                }
                if isSyncing {
                    ProgressView("Connecting...")
                        .progressViewStyle(CircularProgressViewStyle(tint: .black))
                        .padding()
                }
                if let error = viewModel.error, !error.isEmpty {
                    Text(error)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                        .onAppear {
                            isSyncing = false
                        }
                }
                Spacer()
            }
        }
        .onReceive(viewModel.$isAppleMusicAuthorized) { isAuthorized in
            if isAuthorized {
                isSyncing = false
                Task {
                    await authViewModel.setProviderAndContinue("apple_music")
                    await authViewModel.didConnectPlatform()
                }
            }
        }
        .onReceive(viewModel.$isSpotifyAuthorized) { isAuthorized in
            if isAuthorized {
                isSyncing = false
                Task {
                    await authViewModel.setProviderAndContinue("spotify")
                    await authViewModel.didConnectPlatform()
                }
            }
        }
    }
    
    private func connectAppleMusic() {
        Task {
            await viewModel.connectAppleMusicAsync()
        }
    }
    
    private func connectSpotify() {
        Task {
            do {
                let url = try await SpotifyAuthService.shared.getAuthorizationURL()
                await MainActor.run {
                    self.spotifyAuthURL = url
                    self.showingSpotifyAuth = true
                }
            } catch {
                // Handle authorization error silently
            }
        }
    }
    
    private func handleSpotifyCallback(url: URL) {
        Task {
            do {
                let code = try await SpotifyAuthService.shared.handleCallbackAsync(url: url)
                let tokenResponse = try await SpotifyAuthService.shared.exchangeCodeForTokenAsync(code: code)
                
                // Save tokens
                SpotifyAuthService.shared.saveTokens(
                    accessToken: tokenResponse.accessToken,
                    refreshToken: tokenResponse.refreshToken ?? ""
                )
                
                await MainActor.run {
                    authViewModel.setProviderAndContinue("spotify")
                }
            } catch {
                await MainActor.run {
                    viewModel.error = error.localizedDescription
                }
            }
        }
    }
}

#Preview {
    MusicPlatformConnectView()
        .environmentObject(MusicPlatformAuthViewModel.shared)
        .environmentObject(AuthViewModel())
} 