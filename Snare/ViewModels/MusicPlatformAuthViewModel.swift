import SwiftUI
import Combine
import MusicKit

@MainActor
class MusicPlatformAuthViewModel: ObservableObject {
    static let shared = MusicPlatformAuthViewModel()
    @Published var isSpotifyAuthorized = false
    @Published var isAppleMusicAuthorized = false
    @Published var error: String?
    @Published var isInitialized = false
    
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
        
        // Mark as initialized
        await MainActor.run {
            self.isInitialized = true
        }
    }
    
    init() {
        Task {
            await checkExistingAuthorizations()
        }
    }
    
    // Method to ensure authorization check is complete
    func ensureInitialized() async {
        if !isInitialized {
            await checkExistingAuthorizations()
        }
    }
    
    func connectSpotify() {
        spotifyService.authorize()
    }
    
    func connectAppleMusic() {
        Task { [weak self] in
            guard let self = self else { return }
            let status = await self.appleMusicService.requestAuthorization()
            self.isAppleMusicAuthorized = status == .authorized
            if status != .authorized {
                self.error = "Apple Music authorization failed. Please check your settings and try again."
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
    
    // New: Async OAuth sign-in for Apple Music
    func signInWithAppleMusic() async throws {
        let status = await appleMusicService.requestAuthorization()
        await MainActor.run {
            self.isAppleMusicAuthorized = status == .authorized
        }
        if status != .authorized {
            let error = NSError(domain: "MusicPlatformAuth", code: 401, userInfo: [NSLocalizedDescriptionKey: "Apple Music authorization failed. Please check your settings and try again."])
            await MainActor.run {
                self.error = error.localizedDescription
            }
            throw error
        }
    }

    // New: Async OAuth sign-in for Spotify
    func signInWithSpotify() async throws {
        // Start the Spotify OAuth flow by opening the login page
        spotifyService.authorize()
        // The rest of the flow (handling the callback and exchanging the code for tokens)
        // should be handled in your app's URL handler (e.g., onOpenURL in SwiftUI or AppDelegate)
        // This method only initiates the flow and does not complete the authorization.
    }
    
    // Async version for Swift Concurrency
    func connectAppleMusicAsync() async {
        let status = await self.appleMusicService.requestAuthorization()
        await MainActor.run {
            self.isAppleMusicAuthorized = status == .authorized
            if status != .authorized {
                self.error = "Apple Music authorization failed. Please check your settings and try again."
            }
        }
    }
} 