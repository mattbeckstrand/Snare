import SwiftUI
import Combine
import MusicKit

/// Modal view for music provider setup within the chat
struct PostAuthMusicProviderModalView: View {
    @EnvironmentObject var viewModel: MusicPlatformAuthViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isConnecting = false
    @State private var errorMessage: String?
    @Environment(\.colorScheme) private var colorScheme
    
    // Spotify-specific state - removed URL handling as it's managed internally
    
    let onComplete: () -> Void
    
    var body: some View {
        NavigationView {
            VStack(spacing: 32) {
                Spacer()
                
                // Header
                VStack(spacing: 16) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 60, weight: .light))
                        .foregroundColor(.blue)
                    
                    VStack(spacing: 8) {
                        Text("Connect Your Music")
                            .font(.system(size: 24, weight: .bold))
                        
                        Text("Link your music account to sync your listening history and get personalized recommendations")
                            .font(.system(size: 16))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }
                }
                
                // Platform Options
                VStack(spacing: 16) {
                    // Apple Music
                    Button(action: connectAppleMusic) {
                        HStack(spacing: 16) {
                            Image(systemName: "music.note")
                                .font(.system(size: 24, weight: .medium))
                                .foregroundColor(.primary)
                                .frame(width: 32)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Apple Music")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(.primary)
                                
                                Text("Sync your library and playlists")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(.systemGray6))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16)
                                        .stroke(Color(.systemGray4), lineWidth: 1)
                                )
                        )
                    }
                    .disabled(isConnecting)
                    
                    // Spotify
                    Button(action: connectSpotify) {
                        HStack(spacing: 16) {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 32, height: 32)
                                .overlay(
                                    Text("♫")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(.white)
                                )
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Spotify")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(.primary)
                                
                                Text("Access your listening history")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(.systemGray6))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16)
                                        .stroke(Color(.systemGray4), lineWidth: 1)
                                )
                        )
                    }
                    .disabled(isConnecting)
                }
                .padding(.horizontal, 24)
                
                if let errorMessage = errorMessage {
                    Text(errorMessage)
                        .foregroundColor(.red)
                        .font(.system(size: 14))
                        .padding(.horizontal, 24)
                }
                
                if isConnecting {
                    HStack(spacing: 8) {
                        ProgressView()
                            .scaleEffect(0.8)
                        Text("Connecting...")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
                
                // Skip option
                VStack(spacing: 16) {
                    Button("Skip for now") {
                        onComplete()
                        dismiss()
                    }
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                    
                    Text("You can always connect later in Settings")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .padding(.bottom, 32)
            }
            .navigationTitle("Music Setup")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
        }
        .sheet(isPresented: $viewModel.showSpotifyWaitlist) {
            SpotifyWaitlistView(authViewModel: viewModel)
        }
        .onReceive(viewModel.$isSpotifyAuthorized) { isAuthorized in
            if isAuthorized {
                Task {
                    await handleSuccessfulConnection(platform: "spotify")
                }
            }
        }
        .onReceive(viewModel.$error) { error in
            if let error = error {
                errorMessage = error
                isConnecting = false
            }
        }
    }
    
    private func connectAppleMusic() {
        isConnecting = true
        errorMessage = nil
        
        Task {
            do {
                try await viewModel.signInWithAppleMusic()
                await handleSuccessfulConnection(platform: "apple_music")
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isConnecting = false
                }
            }
        }
    }
    
    private func connectSpotify() {
        isConnecting = true
        errorMessage = nil
        
        // Use the existing connectSpotify method which handles the OAuth flow
        viewModel.connectSpotify()
        
        // Reset connecting state after a brief delay to show feedback
        Task {
            try await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
            await MainActor.run {
                isConnecting = false
            }
        }
    }
    
    private func handleSuccessfulConnection(platform: String) async {
        await MainActor.run {
            isConnecting = false
            errorMessage = nil
        }
        
        // Save the connection using the platform identifier string
        Task {
            authViewModel.setProviderAndContinue(platform)
            // Always trigger a sync after successful connection
            await ListeningHistoryService.shared.syncAllPlatforms()
            
            await MainActor.run {
                onComplete()
                dismiss()
            }
        }
    }
}

#Preview {
    PostAuthMusicProviderModalView(onComplete: {})
        .environmentObject(MusicPlatformAuthViewModel.shared)
        .environmentObject(AuthViewModel())
}
