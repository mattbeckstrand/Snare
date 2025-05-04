import SwiftUI
import Combine
import MusicKit

@MainActor
class MusicPlatformAuthViewModel: ObservableObject {
    static let shared = MusicPlatformAuthViewModel()
    @Published var isSpotifyAuthorized = false
    @Published var isAppleMusicAuthorized = false
    @Published var error: String?
    
    private let spotifyService = SpotifyAuthService.shared
    private let appleMusicService = AppleMusicAuthService.shared
    private var cancellables = Set<AnyCancellable>()
    
    private func checkExistingAuthorizations() async {
        // Check Spotify
        if let _ = spotifyService.getTokens() {
            isSpotifyAuthorized = true
        }
        
        // Check Apple Music
        isAppleMusicAuthorized = await appleMusicService.isAuthorized()
    }
    
    init() {
        Task {
            await checkExistingAuthorizations()
        }
    }
    
    func connectSpotify() {
        spotifyService.authorize()
    }
    
    func connectAppleMusic() {
        Task { [weak self] in
            guard let self = self else { return }
            do {
                try await self.appleMusicService.requestAuthorization()
                let status = await self.appleMusicService.getCurrentAuthStatus()
                self.isAppleMusicAuthorized = status == .authorized
                if status != .authorized {
                    self.error = "Apple Music authorization failed. Please check your settings and try again."
                }
            } catch {
                self.error = "Apple Music authorization failed: \(error.localizedDescription)"
                self.isAppleMusicAuthorized = false
            }
        }
    }
    
    func handleSpotifyCallback(url: URL) {
        spotifyService.handleCallback(url: url)
            .flatMap { code in
                self.spotifyService.exchangeCodeForToken(code: code)
            }
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    if case .failure(let error) = completion {
                        self?.error = "Failed to authenticate with Spotify: \(error.localizedDescription)"
                    }
                },
                receiveValue: { [weak self] response in
                    self?.spotifyService.saveTokens(
                        accessToken: response.accessToken,
                        refreshToken: response.refreshToken ?? ""
                    )
                    self?.isSpotifyAuthorized = true
                }
            )
            .store(in: &cancellables)
    }
    
    func disconnectSpotify() {
        spotifyService.deleteTokens()
        isSpotifyAuthorized = false
    }
    
    func disconnectAppleMusic() {
        appleMusicService.revokeAuthorization()
        isAppleMusicAuthorized = false
    }
} 