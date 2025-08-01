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
        print("🔍 [MusicPlatformAuthViewModel] checkExistingAuthorizations() called")
        print("🔍 [MusicPlatformAuthViewModel] Call stack: \(Thread.callStackSymbols.prefix(5))")
        
        // Check Spotify
        if let _ = try? await spotifyService.getTokens() {
            isSpotifyAuthorized = true
        }
        
        // Check Apple Music
        print("🔍 [MusicPlatformAuthViewModel] About to check Apple Music authorization...")
        isAppleMusicAuthorized = await appleMusicService.isAuthorized()
        print("🔍 [MusicPlatformAuthViewModel] Apple Music authorization result: \(isAppleMusicAuthorized)")
        
        // Mark as initialized
        await MainActor.run {
            self.isInitialized = true
        }
    }

    // Public method to re-evaluate platform authorizations (e.g., after session restoration)
    func refreshAuthorizations() {
        // Only refresh if we've already been initialized (user has interacted with platforms)
        guard isInitialized else {
            print("🔍 [MusicPlatformAuthViewModel] Skipping refreshAuthorizations - not yet initialized")
            return
        }
        Task {
            await checkExistingAuthorizations()
        }
    }
    
    init() {
        // Don't automatically check authorizations on init
        // They will be checked when user explicitly tries to connect a platform
        print("🔍 [MusicPlatformAuthViewModel] Initialized without checking authorizations")
    }
    
    // Method to ensure authorization check is complete
    func ensureInitialized() async {
        // Don't auto-initialize - this would trigger Apple Music permission prompts
        // Only initialize when user explicitly chooses a platform
        print("🔍 [MusicPlatformAuthViewModel] ensureInitialized() called but skipping auto-check to prevent permission prompts")
        
        // Mark as initialized without checking to prevent loops
        if !isInitialized {
            await MainActor.run {
                self.isInitialized = true
            }
        }
    }
    
    func connectSpotify() {
        Task {
            do {
                isLoading = true
                print("🎵 [MusicPlatformAuthViewModel] User explicitly chose Spotify - starting authorization")
                let result = await spotifyService.authorize()
                
                switch result {
                case .fullAccess:
                    print("[MusicPlatformAuth] Spotify quota available - OAuth started")
                    // OAuth flow will continue via handleSpotifyCallback
                case .waitlisted:
                    print("[MusicPlatformAuth] Spotify quota full - showing waitlist")
                    showSpotifyWaitlist = true
                }
                self.isInitialized = true // Mark as initialized since user made explicit choice
            } catch {
                self.error = "Failed to connect to Spotify: \(error.localizedDescription)"
            }
            isLoading = false
        }
    }
    
    func connectAppleMusic() {
        Task { [weak self] in
            guard let self = self else { return }
            print("🎵 [MusicPlatformAuthViewModel] User explicitly chose Apple Music - requesting authorization")
            let status = await self.appleMusicService.requestAuthorization()
            self.isAppleMusicAuthorized = status == .authorized
            self.isInitialized = true // Mark as initialized since user made explicit choice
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