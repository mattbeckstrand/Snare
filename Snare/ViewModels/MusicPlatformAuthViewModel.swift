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
    @Published var isLoading = false
    @Published var isLoadingOnboarding = false
    @Published var showSpotifyWaitlist = false
    
    private let spotifyService = SpotifyAuthService.shared
    private let appleMusicService = AppleMusicAuthService.shared
    private var cancellables = Set<AnyCancellable>()
    private var isHandlingCallback = false

    private func checkExistingAuthorizations() async {
        // Check Spotify
        if let _ = try? await spotifyService.getTokens() {
            isSpotifyAuthorized = true
        }
        
        // Check Apple Music
        isAppleMusicAuthorized = await appleMusicService.isAuthorized()
        
        // Mark as initialized
        await MainActor.run {
            self.isInitialized = true
        }
    }

    // Public method to re-evaluate platform authorizations (e.g., after session restoration)
    func refreshAuthorizations() {
        Task {
            await checkExistingAuthorizations()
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
        Task {
            do {
                isLoading = true
                let result = await spotifyService.authorize()
                
                switch result {
                case .fullAccess:
                    print("[MusicPlatformAuth] Spotify quota available - OAuth started")
                    // OAuth flow will continue via handleSpotifyCallback
                case .waitlisted:
                    print("[MusicPlatformAuth] Spotify quota full - showing waitlist")
                    showSpotifyWaitlist = true
                }
            } catch {
                self.error = "Failed to connect to Spotify: \(error.localizedDescription)"
            }
            isLoading = false
        }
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
        
        guard !isHandlingCallback else {
            return
        }
        isHandlingCallback = true
        
        Task {
            do {
                let code = try await spotifyService.handleCallbackAsync(url: url)
                
                let response = try await spotifyService.exchangeCodeForTokenAsync(code: code)
                
                try await self.spotifyService.saveTokens(
                    accessToken: response.accessToken,
                    refreshToken: response.refreshToken ?? "",
                    expiresIn: response.expiresIn
                )
                
                // Verify tokens were saved by trying to retrieve them
                let savedConnection = try await spotifyService.getTokens()
                if let connection = savedConnection {
                } else {
                }
                
                await MainActor.run {
                    self.isSpotifyAuthorized = true
                }
                
            } catch {
                await MainActor.run {
                    self.error = "Failed to authenticate with Spotify: \(error.localizedDescription)"
                }
            }
            
            await MainActor.run {
                self.isHandlingCallback = false
            }
        }
    }
    
    func joinSpotifyWaitlist() {
        Task {
            do {
                isLoading = true
                try await spotifyService.saveWaitlistUser()
                showSpotifyWaitlist = false
                isSpotifyAuthorized = true // They have limited access
                print("[MusicPlatformAuth] User joined Spotify waitlist")
            } catch {
                self.error = "Failed to join waitlist: \(error.localizedDescription)"
            }
            isLoading = false
        }
    }
    
    func disconnectSpotify() {
        Task {
            try? await spotifyService.deleteTokens()
            await MainActor.run {
                self.isSpotifyAuthorized = false
            }
        }
    }
    
    func disconnectAppleMusic() {
        appleMusicService.revokeAuthorization()
        isAppleMusicAuthorized = false
    }
    
    func reset() {
        isSpotifyAuthorized = false
        isAppleMusicAuthorized = false
        error = nil
        isInitialized = false
        isLoading = false
        isLoadingOnboarding = false
        isHandlingCallback = false
        cancellables.removeAll()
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
        _ = await spotifyService.authorize()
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