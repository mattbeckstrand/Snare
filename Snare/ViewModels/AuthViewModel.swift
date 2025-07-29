import SwiftUI
import Combine
import Supabase

@MainActor
class AuthViewModel: ObservableObject {
    @Published var isAuthenticated = false
    @Published var user: Profile?
    @Published var error: String?
    @Published var availableMusicPlatforms: [MusicPlatform] = []
    @Published var selectedPlatform: MusicPlatform?
    @Published var platformConnections: [PlatformConnection] = []
    @Published var isConnectingPlatform = false
    @Published var isLoading = false
    @Published var isLoadingOnboarding = false
    @Published var showingPasswordReset = false
    @Published var passwordResetEmail = ""
    @Published var passwordResetSent = false
    
    enum AuthState {
        case signedOut
        case onboardingProfile
        case onboardingPlatform
        case complete
    }
    
    @Published var authState: AuthState = .signedOut
    @Published var profile: Profile?
    
    private var cancellables = Set<AnyCancellable>()
    private let authService = AuthService.shared
    private let profileService = ProfileService.shared
    private let supabaseService = SupabaseService.shared
    
    init() {
        listenToAuthState()
        
        // Listen for session restoration failures
        NotificationCenter.default.addObserver(
            forName: .sessionRestorationFailed,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            if let errorMessage = notification.object as? String {
                self?.handleSessionRestorationFailure(errorMessage)
            }
        }
        
        // Check for existing session on startup
        Task {
            await checkExistingSession()
        }
    }
    
    private func listenToAuthState() {
        Task {
            for await (event, session) in authService.authStateChanges {
                await MainActor.run {
                    switch event {
                    case .signedIn:
                        if let session = session {
                            self.authService.session = session
                            self.checkOnboardingState()
                        }
                    case .signedOut:
                        self.authService.session = nil
                        self.authState = .signedOut
                    case .userUpdated:
                        if let session = session {
                            self.authService.session = session
                        }
                    default:
                        break
                    }
                }
            }
        }
    }
    
    private func checkExistingSession() async {
        await MainActor.run {
            self.isLoadingOnboarding = true
        }
        
        // Give the AuthService enough time to restore session with retries
        // AuthService does up to 3 retries with exponential backoff (1s + 2s + 4s = 7s total)
        // We'll wait up to 8 seconds to account for network delays
        try? await Task.sleep(nanoseconds: 8_000_000_000) // 8 seconds
        
        if let _ = authService.session {
            await MainActor.run {
                self.isAuthenticated = true
            }
            checkOnboardingState()
        } else {
            await MainActor.run {
                self.isLoadingOnboarding = false
                self.authState = .signedOut
            }
        }
    }
    
    // Check onboarding state after login/signup
    func checkOnboardingState() {
        Task {
            await MainActor.run {
                self.isLoadingOnboarding = true
                self.error = nil
            }
            
            do {
                // Step 1: Fetch the user's profile. This is the source of truth.
                let profile = try await profileService.fetchCurrentUserProfileAsync()
                await MainActor.run {
                    self.user = profile
                }
                print("[Onboarding] profile.onboarding_completed: \(profile.onboarding_completed ?? false)")
                
                // Step 2: Check if the user has completed the initial profile setup.
                if profile.onboarding_completed != true {
                    print("[Onboarding] Profile not complete, going to onboardingProfile")
                    await MainActor.run {
                        self.isLoadingOnboarding = false
                        self.authState = .onboardingProfile
                    }
                    return
                }
                
                // Step 3: If profile is complete, check for music platform connections.
                let platformAuthViewModel = MusicPlatformAuthViewModel.shared
                await platformAuthViewModel.ensureInitialized()
                
                // Only consider local auth valid if there is a matching db connection
                let connections = try await supabaseService.fetchUserPlatformConnectionsAsync()
                let hasDbConnections = !connections.isEmpty
                let spotifyPlatformId = UUID(uuidString: "b715612c-4085-45a6-9894-83c77448d6e5")!
                let appleMusicPlatformId = UUID(uuidString: "245d86e8-4d9a-4e6b-8c6c-551b3830f4af")!
                let hasLocalAuth = (platformAuthViewModel.isSpotifyAuthorized && connections.contains { $0.platformId == spotifyPlatformId }) ||
                                   (platformAuthViewModel.isAppleMusicAuthorized && connections.contains { $0.platformId == appleMusicPlatformId })
                print("[Onboarding] hasLocalAuth: \(hasLocalAuth)")
                print("[Onboarding] hasDbConnections: \(hasDbConnections)")
                print("[Onboarding] connections count: \(connections.count)")
                print("[Onboarding] isSpotifyAuthorized: \(platformAuthViewModel.isSpotifyAuthorized)")
                print("[Onboarding] isAppleMusicAuthorized: \(platformAuthViewModel.isAppleMusicAuthorized)")
                
                if !hasLocalAuth && !hasDbConnections {
                    print("[Onboarding] No platform connected, going to onboardingPlatform")
                    await MainActor.run {
                        self.isLoadingOnboarding = false
                        self.authState = .onboardingPlatform
                        print("[Onboarding] Auth state set to: \(self.authState)")
                    }
                    return
                }
                
                // Step 4: If profile is complete and platforms are connected, onboarding is done.
                print("[Onboarding] Onboarding complete, going to complete state")
                await MainActor.run {
                    self.isLoadingOnboarding = false
                    self.authState = .complete
                    print("[Onboarding] Auth state set to: \(self.authState)")
                }
                
                // Mark that this is the first launch after onboarding completion
                UserDefaults.standard.set(true, forKey: "isFirstLaunchAfterOnboarding")
                
                // Request full notification permissions after onboarding completion
                Task {
                    print("🔔 [AuthViewModel] Onboarding complete - requesting full notification permissions")
                    let granted = await PushNotificationService.shared.requestFullAuthorization()
                    if granted {
                        print("✅ [AuthViewModel] Full notification permissions granted after onboarding")
                    } else {
                        print("❌ [AuthViewModel] Full notification permissions not granted after onboarding")
                    }
                }
                
                // Trigger onboarding sync to pull the latest 30 tracks from each platform
                print("[Onboarding] Triggering onboarding sync to pull latest 30 tracks")
                Task {
                    await ListeningHistoryService.shared.syncOnboardingTracks()
                }
                
            } catch {
                let nsError = error as NSError
                if nsError.domain == "ProfileService" && nsError.code == 404 {
                    // Profile not found - try refreshing session first
                    print("🔄 [AuthViewModel] Profile not found, attempting session refresh...")
                    
                    do {
                        await authService.restoreSession()
                        
                        if let _ = authService.getCurrentSession() {
                            // Session restored, retry profile fetch
                            let profile = try await profileService.fetchCurrentUserProfileAsync()
                            await MainActor.run {
                                self.user = profile
                                self.isLoadingOnboarding = false
                                self.authState = .complete
                            }
                            return
                        }
                    } catch {
                        print("❌ [AuthViewModel] Session refresh failed: \(error)")
                    }
                    
                    // Show error but don't immediately logout - let user retry
                    await MainActor.run {
                        self.error = "Unable to load your profile. Please check your connection and try again."
                        self.isLoadingOnboarding = false
                        // Keep current auth state instead of logging out
                    }
                } else {
                    await MainActor.run {
                        self.error = "Failed to check your account status. Please try again."
                        // Don't logout for non-404 errors
                    }
                }
                // In case of any error, we reset the loading state
                await MainActor.run {
                    self.isLoadingOnboarding = false
                    // Only set to signedOut if we actually signed out above
                    if nsError.domain == "ProfileService" && nsError.code == 404 {
                        self.authState = .signedOut
                    }
                }
            }
        }
    }
    
    // Call this after profile creation
    func didCreateProfile() async {
        print("[Onboarding] didCreateProfile called")
        await checkOnboardingState()
        print("[Onboarding] didCreateProfile completed, auth state: \(self.authState)")
    }
    
    // Call this after platform connection
    func didConnectPlatform() async {
        print("[Onboarding] didConnectPlatform called")
        await checkOnboardingState()
        print("[Onboarding] didConnectPlatform completed, auth state: \(self.authState)")
    }
    
    func refreshUser() async {
        do {
            let profile = try await profileService.fetchCurrentUserProfileAsync()
            await MainActor.run {
                self.user = profile
            }
        } catch {
            // Handle or log the error
        }
    }
    
    func signIn(email: String, password: String) {
        isLoading = true
        error = nil
        
        Task {
            do {
                _ = try await authService.signIn(email: email, password: password)
                await MainActor.run {
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    if let authError = error as? AuthError {
                        self.error = authError.localizedDescription
                    } else {
                        self.error = error.localizedDescription
                    }
                }
            }
        }
    }
    
    func signUp(email: String, password: String, username: String) {
        isLoading = true
        error = nil
        
        Task {
            do {
                _ = try await authService.signUp(email: email, password: password, username: username)
                await MainActor.run {
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    if let authError = error as? AuthError {
                        self.error = authError.localizedDescription
                    } else {
                        self.error = error.localizedDescription
                    }
                }
            }
        }
    }
    
    /// Parse Supabase error and return a user-friendly message
    private static func parseSupabaseError(_ error: Error) -> String {
        let errorString = error.localizedDescription
        if errorString.contains("user_already_exists") {
            return "An account with this email already exists. Please log in or use a different email."
        }
        if errorString.contains("invalid login credentials") {
            return "Invalid email or password. Please try again."
        }
        if errorString.contains("422") {
            return "Invalid input. Please check your email and password."
        }
        // Add more cases as needed
        return "Unexpected response from server. Please try again or check your credentials."
    }
    
    func signOut() {
        Task {
            do {
                try await authService.signOut()
                await MainActor.run {
                    self.isAuthenticated = false
                    self.authState = .signedOut
                    self.user = nil
                    
                    // Reset all relevant services and view models
                    MusicPlatformAuthViewModel.shared.reset()
                    ListeningHistoryService.shared.reset()
                    ProfileViewModel.shared.clearAllCache()
                }
            } catch {
                await MainActor.run {
                    self.error = error.localizedDescription
                }
            }
        }
    }
    
    func fetchAvailableMusicPlatforms() {
        supabaseService.fetchMusicPlatforms()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.error = error.localizedDescription
                }
            } receiveValue: { [weak self] platforms in
                self?.availableMusicPlatforms = platforms
                if platforms.count > 0 {
                    self?.selectedPlatform = platforms.first
                }
            }
            .store(in: &cancellables)
    }
    
    func selectMusicPlatform(platform: MusicPlatform) {
        self.selectedPlatform = platform
    }
    
    func connectToSelectedPlatform() {
        guard let platform = selectedPlatform else {
            self.error = "No platform selected"
            return
        }
        
        self.isConnectingPlatform = true
        
        // In a real app, this would initiate OAuth flow with the platform
        // For mock purposes, we'll simulate success after a delay
        
        if supabaseService.useMockData {
            // Simulate delay for mock implementation
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                self?.mockConnectToPlatform(platform: platform)
            }
        } else {
            // This would trigger the real OAuth flow and handle the callback
            if platform.apiIdentifier == "spotify" {
                // Start Spotify OAuth flow
                Task {
                    _ = await SpotifyAuthService.shared.authorize()
                }
            } else if platform.apiIdentifier == "apple_music" {
                // Start Apple Music OAuth flow
                // This would be implemented similarly to Spotify
                self.error = "Apple Music OAuth flow not implemented in this demo"
                self.isConnectingPlatform = false
            } else {
                self.error = "Unsupported platform"
                self.isConnectingPlatform = false
            }
        }
    }
    
    /// Handle the OAuth callback URL
    /// - Parameter url: The callback URL
    func handleOAuthCallback(url: URL) {
        // Handle OAuth callback from Spotify
        if url.scheme == "snare" {
            let components = URLComponents(url: url, resolvingAgainstBaseURL: true)
            if let code = components?.queryItems?.first(where: { $0.name == "code" })?.value,
               let platform = selectedPlatform {
                // Process the OAuth code
                Task {
                    do {
                        let connection = try await supabaseService.connectToMusicPlatformAsync(platformID: platform.id.uuidString, authCode: code)
                        await MainActor.run {
                            self.platformConnections.append(connection)
                            self.isConnectingPlatform = false
                            self.authState = .complete
                        }
                        await self.syncAllPlatforms()
                    } catch {
                        await MainActor.run {
                            self.error = error.localizedDescription
                            self.isConnectingPlatform = false
                        }
                    }
                }
            }
        }
    }
    
    private func mockConnectToPlatform(platform: MusicPlatform) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self = self else { return }
            if let userId = self.authService.session?.user.id {
                let updatedUser = Profile(
                    id: userId.uuidString,
                    username: self.user?.username ?? "newuser",
                    display_name: self.user?.display_name ?? "New User",
                    avatar_url: self.user?.avatar_url,
                    bio: self.user?.bio ?? "I love music!",
                    created_at: self.user?.created_at ?? ISO8601DateFormatter().string(from: Date()),
                    theme_preference: self.user?.theme_preference,
                    notification_settings: self.user?.notification_settings,
                    privacy_settings: self.user?.privacy_settings,
                    website_links: self.user?.website_links,
                    name: self.user?.name,
                    provider: platform.id.uuidString,
                    password: self.user?.password
                )
                self.user = updatedUser
                self.isConnectingPlatform = false
                self.authState = .complete
                
                // Create mock platform connection
                let mockConnection = PlatformConnection(
                    id: Foundation.UUID(),
                    userId: userId,
                    platformId: platform.id,
                    accessToken: "mock-access-token",
                    refreshToken: "mock-refresh-token",
                    tokenExpiresAt: Date().addingTimeInterval(3600),
                    isActive: true,
                    status: "active", // Fix: Add status for mock object
                    createdAt: Date(),
                    updatedAt: Date()
                )
                
                // Add to our collection
                self.platformConnections.append(mockConnection)
                
                // Sync history in background
                self.syncAllPlatforms()
            }
        }
    }
    
    func syncAllPlatforms() {
        Task {
            do {
                try await ListeningHistoryService.shared.syncAllPlatforms()
            } catch {
                // Handle sync error silently for now
            }
        }
    }
    
    func refreshSession() async {
        if authService.getCurrentSession() != nil {
            await MainActor.run { self.isAuthenticated = true }
            await checkOnboardingState()
        } else {
            await MainActor.run {
                self.isAuthenticated = false
                self.authState = .signedOut
                self.user = nil
            }
        }
    }
    
    func retryOnboarding() {
        Task {
            do {
                // Fetch the latest profile before updating
                let userId = authService.session?.user.id ?? Foundation.UUID()
                let profile = try await profileService.fetchUserProfile(userId: userId.uuidString)
                
                await MainActor.run {
                    self.user = profile
                }
                
                // Update the profile with the current provider
                if var updatedUser = self.user {
                    updatedUser = updatedUser
                    
                    try await profileService.updateProfile(updatedUser)
                    
                    await MainActor.run {
                        self.user = updatedUser
                        self.authState = .complete
                    }
                }
            } catch {
                // Handle error silently
            }
        }
    }
    
    // Set provider and continue onboarding
    func setProviderAndContinue(_ provider: String) {
        Task {
            do {
                // Fetch the latest profile before updating
                let userId = authService.session?.user.id ?? UUID()
                let profile = try await profileService.fetchUserProfile(userId: userId.uuidString)
                
                await MainActor.run {
                    self.user = profile
                }
                
                // Update the profile with the current provider
                if var updatedUser = self.user {
                    updatedUser = updatedUser
                    
                    try await profileService.updateProfile(updatedUser)
                    
                    await MainActor.run {
                        self.user = updatedUser
                        self.authState = .complete
                    }
                }
            } catch {
                // Handle error silently
            }
        }
    }
    
    // MARK: - Account Deletion
    /// Wraps AuthService.deleteAccount() with loading/error handling for UI.
    func deleteAccount() {
        isLoading = true
        error = nil
        Task {
            do {
                _ = try await authService.deleteAccount()
                await MainActor.run {
                    self.isLoading = false
                    self.isAuthenticated = false
                    self.authState = .signedOut
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.error = error.localizedDescription
                }
            }
        }
    }
    
    // MARK: - Session Restoration Handling
    
    private func handleSessionRestorationFailure(_ errorMessage: String) {
        // Only show session restoration error if user was previously authenticated
        guard isAuthenticated || authState != .signedOut else {
            print("🔄 [AuthViewModel] Session restoration failed but user not authenticated, skipping error message")
            return
        }
        
        print("🔄 [AuthViewModel] Session restoration failed, offering retry option")
        self.error = "Your session has expired. This often happens when the app is backgrounded for a while."
        // Don't immediately logout - user can retry or manually sign in
    }
    
    func retrySessionRestoration() {
        error = nil
        Task {
            await authService.restoreSession()
            
            // Check if restoration worked
            if authService.getCurrentSession() != nil {
                await MainActor.run {
                    self.isAuthenticated = true
                    self.error = nil
                }
                checkOnboardingState()
            } else {
                await MainActor.run {
                    self.error = "Unable to restore your session. Please sign in again."
                }
            }
        }
    }
    
    // MARK: - Password Reset
    
    func resetPassword() {
        guard !passwordResetEmail.isEmpty else {
            error = "Please enter your email address"
            return
        }
        
        isLoading = true
        error = nil
        
        Task {
            do {
                try await authService.resetPassword(email: passwordResetEmail)
                await MainActor.run {
                    self.isLoading = false
                    self.passwordResetSent = true
                    self.error = nil
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.error = "Failed to send reset email: \(error.localizedDescription)"
                }
            }
        }
    }
    
    func dismissPasswordReset() {
        showingPasswordReset = false
        passwordResetEmail = ""
        passwordResetSent = false
        error = nil
    }
} 