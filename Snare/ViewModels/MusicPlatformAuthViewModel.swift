import SwiftUI
import Combine
import MusicKit

class MusicPlatformAuthViewModel: ObservableObject {
    @Published var isSpotifyAuthorized = false
    @Published var isAppleMusicAuthorized = false
    @Published var error: String?
    
    private let spotifyService = SpotifyAuthService.shared
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        checkExistingAuthorizations()
    }
    
    private func checkExistingAuthorizations() {
        // Check Spotify
        if let _ = spotifyService.getTokens() {
            isSpotifyAuthorized = true
        }
        
        // Check Apple Music
        Task {
            do {
                let status = try await MusicAuthorization.request()
                DispatchQueue.main.async {
                    self.isAppleMusicAuthorized = status == .authorized
                }
            } catch {
                DispatchQueue.main.async {
                    self.error = "Failed to check Apple Music authorization: \(error.localizedDescription)"
                }
            }
        }
    }
    
    func connectSpotify() {
        spotifyService.authorize()
    }
    
    func connectAppleMusic() {
        Task {
            do {
                let status = try await MusicAuthorization.request()
                DispatchQueue.main.async {
                    self.isAppleMusicAuthorized = status == .authorized
                    if status != .authorized {
                        self.error = "Apple Music authorization failed"
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.error = "Failed to authorize Apple Music: \(error.localizedDescription)"
                }
            }
        }
    }
    
    func handleSpotifyCallback(url: URL) {
        spotifyService.handleCallback(url: url)
            .flatMap { code in
                self.spotifyService.exchangeCodeForToken(code: code)
            }
            .sink(
                receiveCompletion: { [weak self] completion in
                    if case .failure(let error) = completion {
                        DispatchQueue.main.async {
                            self?.error = "Failed to authenticate with Spotify: \(error.localizedDescription)"
                        }
                    }
                },
                receiveValue: { [weak self] response in
                    self?.spotifyService.saveTokens(
                        accessToken: response.accessToken,
                        refreshToken: response.refreshToken ?? ""
                    )
                    DispatchQueue.main.async {
                        self?.isSpotifyAuthorized = true
                    }
                }
            )
            .store(in: &cancellables)
    }
    
    func disconnectSpotify() {
        spotifyService.deleteTokens()
        isSpotifyAuthorized = false
    }
    
    func disconnectAppleMusic() {
        // Apple Music doesn't need explicit disconnection
        // Users can manage this in their device settings
        isAppleMusicAuthorized = false
    }
} 