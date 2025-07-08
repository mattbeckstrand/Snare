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
        print("[DEBUG] Spotify: handleSpotifyCallback called with URL: \(url)")
        
        guard !isHandlingCallback else {
            print("[DEBUG] Spotify: Callback handling already in progress. Ignoring.")
            return
        }
        isHandlingCallback = true
        
        Task {
            do {
                print("[DEBUG] Spotify: Extracting authorization code from URL...")
                let code = try await spotifyService.handleCallbackAsync(url: url)
                print("[DEBUG] Spotify: Authorization code extracted: \(code.prefix(10))...")
                
                print("[DEBUG] Spotify: Exchanging code for tokens...")
                let response = try await spotifyService.exchangeCodeForTokenAsync(code: code)
                print("[DEBUG] Spotify: Token exchange successful")
                print("[DEBUG] Spotify: Access token received: \(response.accessToken.prefix(10))...")
                print("[DEBUG] Spotify: Refresh token received: \(response.refreshToken?.prefix(10) ?? "none")...")
                print("[DEBUG] Spotify: Expires in: \(response.expiresIn) seconds")
                
                print("[DEBUG] Spotify: Saving tokens to database...")
                try await self.spotifyService.saveTokens(
                    accessToken: response.accessToken,
                    refreshToken: response.refreshToken ?? "",
                    expiresIn: response.expiresIn
                )
                print("[DEBUG] Spotify: Tokens saved successfully")
                
                // Verify tokens were saved by trying to retrieve them
                print("[DEBUG] Spotify: Verifying saved tokens...")
                let savedConnection = try await spotifyService.getTokens()
                if let connection = savedConnection {
                    print("[DEBUG] Spotify: Token verification successful")
                    print("[DEBUG] Spotify: Saved access token: \(connection.accessToken.prefix(10))...")
                    print("[DEBUG] Spotify: Token expires at: \(connection.tokenExpiresAt?.description ?? "unknown")")
                } else {
                    print("[DEBUG] Spotify: ❌ Token verification failed - no tokens found after saving!")
                }
                
                await MainActor.run {
                    self.isSpotifyAuthorized = true
                    print("[DEBUG] Spotify: isSpotifyAuthorized set to true.")
                }
                
            } catch {
                await MainActor.run {
                    self.error = "Failed to authenticate with Spotify: \(error.localizedDescription)"
                    print("[DEBUG] Spotify: ❌ Auth failed: \(error.localizedDescription)")
                    print("[DEBUG] Spotify: Error type: \(type(of: error))")
                }
            }
            
            await MainActor.run {
                self.isHandlingCallback = false
                print("[DEBUG] Spotify: Callback handling completed")
            }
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