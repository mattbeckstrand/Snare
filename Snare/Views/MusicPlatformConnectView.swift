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
                        Task {
                            print("[DEBUG] Apple Music connect button tapped")
                            let status = await MusicAuthorization.request()
                            print("[DEBUG] Apple Music authorization status: \(status)")
                            if status == .authorized {
                                print("[DEBUG] Apple Music authorized, calling setProviderAndContinue")
                                print("[DEBUG] Profile before update: \(String(describing: authViewModel.user))")
                                await authViewModel.setProviderAndContinue("apple_music")
                                print("[DEBUG] Called setProviderAndContinue for apple_music")
                                await authViewModel.didConnectPlatform()
                            } else {
                                print("[DEBUG] Apple Music authorization denied")
                                await MainActor.run { viewModel.error = "Apple Music authorization denied. Please enable access in Settings." }
                            }
                            isSyncing = false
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
                    .disabled(isSyncing)
                }
                if isSyncing {
                    ProgressView("Connecting...")
                        .progressViewStyle(CircularProgressViewStyle(tint: .black))
                        .padding()
                }
                if let error = viewModel.error {
                    Text(error)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                Spacer()
            }
        }
        .onReceive(viewModel.$isSpotifyAuthorized) { isAuthorized in
            if isAuthorized {
                print("[DEBUG] Spotify authorized, exchanging code for tokens and updating provider")
                isSyncing = false
                Task {
                    // After Spotify is authorized, set provider and advance onboarding
                    await authViewModel.setProviderAndContinue("spotify")
                    await authViewModel.didConnectPlatform()
                }
            }
        }
    }
    
    // Helper to connect Apple Music using AppleMusicAuthService and update provider
    private func connectAppleMusicAuthServiceAndSetProvider() async -> Bool {
        await MainActor.run { viewModel.error = nil }
        do {
            try await AppleMusicAuthService.shared.requestAuthorization()
            let status = await AppleMusicAuthService.shared.getCurrentAuthStatus()
            if status == .authorized {
                await authViewModel.setProviderAndContinue("apple_music")
                return true
            } else {
                await MainActor.run { viewModel.error = "Apple Music permission denied. Please enable access in Settings." }
                return false
            }
        } catch {
            await MainActor.run { viewModel.error = error.localizedDescription }
            return false
        }
    }
}

#Preview {
    MusicPlatformConnectView()
} 