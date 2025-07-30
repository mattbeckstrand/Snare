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
    
    // PHASE 1 OPTIMIZATION: Cache authentication state to avoid repeated checks
    private var hasCheckedInitialSession = false
    private var cachedAuthState: AuthState?
    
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
        
        // PHASE 1 OPTIMIZATION: Check for existing session immediately without blocking
        Task {
            await checkExistingSessionOptimized()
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
    
    // PHASE 1 OPTIMIZATION: Optimized session checking with caching
    private func checkExistingSessionOptimized() async {
        await MainActor.run {
            self.isLoadingOnboarding = true
        }
        
        // PHASE 1 OPTIMIZATION: Use cached auth state if available
        if let cachedState = cachedAuthState {
            await MainActor.run {
                self.authState = cachedState
                self.isLoadingOnboarding = false
                if cachedState == .complete {
                    self.isAuthenticated = true
                }
            }
            return
        }
        
        // PHASE 1 OPTIMIZATION: Reduced timeout from 3 seconds to 1.5 seconds for faster startup
        // Give the AuthService enough time to restore session with retries
        try? await Task.sleep(nanoseconds: 1_500_000_000) // 1.5 seconds instead of 3
        
        if let _ = authService.session {
            await MainActor.run {
                self.isAuthenticated = true
            }
            await checkOnboardingStateOptimized()
        } else {
            await MainActor.run {
                self.isLoadingOnboarding = false
                self.authState = .signedOut
                self.cachedAuthState = .signedOut
            }
        }
        
        hasCheckedInitialSession = true
    }
    
    // PHASE 1 OPTIMIZATION: Optimized onboarding state checking
    func checkOnboardingStateOptimized() async {
        await MainActor.run {
            self.isLoadingOnboarding = true
            self.error = nil
        }
        
        do {
            // PHASE 1 OPTIMIZATION: Load critical profile data first
            let profile = try await profileService.fetchCurrentUserProfileAsync()
            await MainActor.run {
                self.user = profile
            }
            print("[Onboarding] profile.onboarding_completed: \(profile.onboarding_completed ?? false)")
            
            // PHASE 1 OPTIMIZATION: Check profile completion first (fast)
            if profile.onboarding_completed != true {
                print("[Onboarding] Profile not complete, going to onboardingProfile")
                await MainActor.run {
                    self.isLoadingOnboarding = false
                    self.authState = .onboardingProfile
                    self.cachedAuthState = .onboardingProfile
                }
                return
            }
            
            // PHASE 1 OPTIMIZATION: Defer platform connection check to background
            Task.detached(priority: .background) {
                await self.checkPlatformConnectionsOptimized(profile: profile)
            }
            
            // PHASE 1 OPTIMIZATION: Assume complete for immediate UI response
            await MainActor.run {
                self.isLoadingOnboarding = false
                self.authState = .complete
                self.cachedAuthState = .complete
            }
            
            // PHASE 1 OPTIMIZATION: Mark first launch after onboarding in background
            UserDefaults.standard.set(true, forKey: "isFirstLaunchAfterOnboarding")
            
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
                            self.cachedAuthState = .complete
                        }
                    } else {
                        await MainActor.run {
                            self.isLoadingOnboarding = false
                            self.authState = .signedOut
                            self.cachedAuthState = .signedOut
                        }
                    }
                } catch {
                    await MainActor.run {
                        self.isLoadingOnboarding = false
                        self.authState = .signedOut
                        self.cachedAuthState = .signedOut
                    }
                }
            } else {
                await MainActor.run {
                    self.isLoadingOnboarding = false
                    self.authState = .signedOut
                    self.cachedAuthState = .signedOut
                }
            }
        }
    }
    
    // PHASE 1 OPTIMIZATION: Background platform connection checking
    private func checkPlatformConnectionsOptimized(profile: Profile) async {
        // Only check if profile is complete
        guard profile.onboarding_completed == true else { return }
        
        do {
            // Check for music platform connections in background
            let platformAuthViewModel = MusicPlatformAuthViewModel.shared
            await platformAuthViewModel.ensureInitialized()
            
            // Only consider local auth valid if there is a matching db connection
            let connections = try await supabaseService.fetchUserPlatformConnectionsAsync()
            let hasDbConnections = !connections.isEmpty
            let spotifyPlatformId = UUID(uuidString: "b715612c-4085-45a6-9894-83c77448d6e5")!
            let appleMusicPlatformId = UUID(uuidString: "245d86e8-4d9a-4e6b-8c6c-551b3830f4af")!
            let hasLocalAuth = (platformAuthViewModel.isSpotifyAuthorized && connections.contains { $0.platformId == spotifyPlatformId }) ||
                               (platformAuthViewModel.isAppleMusicAuthorized && connections.contains { $0.platformId == appleMusicPlatformId })
            
            print("[Onboarding] Background check - hasLocalAuth: \(hasLocalAuth)")
            print("[Onboarding] Background check - hasDbConnections: \(hasDbConnections)")
            
            if !hasLocalAuth && !hasDbConnections {
                // PHASE 1 OPTIMIZATION: Update state in background if needed
                await MainActor.run {
                    self.authState = .onboardingPlatform
                    self.cachedAuthState = .onboardingPlatform
                }
                return
            }
            
            // PHASE 1 OPTIMIZATION: Request notification permissions in background
            Task.detached(priority: .background) {
                print("🔔 [AuthViewModel] Background - requesting full notification permissions")
                let granted = await PushNotificationService.shared.requestFullAuthorization()
                if granted {
                    print("✅ [AuthViewModel] Background - full notification permissions granted")
                } else {
                    print("❌ [AuthViewModel] Background - full notification permissions not granted")
                }
            }
            
            // PHASE 1 OPTIMIZATION: Trigger onboarding sync in background
            print("[Onboarding] Background - triggering onboarding sync to pull latest 30 tracks")
            Task.detached(priority: .background) {
                await ListeningHistoryService.shared.syncOnboardingTracks()
            }
            
        } catch {
            print("❌ [AuthViewModel] Background platform check failed: \(error)")
        }
    }
    
    // PHASE 1 OPTIMIZATION: Legacy method for compatibility
    func checkOnboardingState() {
        Task {
            await checkOnboardingStateOptimized()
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