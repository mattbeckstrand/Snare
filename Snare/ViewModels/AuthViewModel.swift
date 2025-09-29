import SwiftUI
import Combine
import Supabase
import PostHog
import UIKit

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
    @Published var pendingSignupEmail: String? = nil
    @Published var emailConfirmationResent: Bool = false
    @Published var loginPrefillEmail: String? = nil
    
    enum AuthState {
        case signedOut
        case onboardingProfile
        case onboardingPlatform
        case onboardingNotifications  // Repurposed: Genres step
        case onboardingWelcome        // Repurposed: Album review step
        case complete
    }
    
    @Published var authState: AuthState = .signedOut
    @Published var profile: Profile?
    
    private var cancellables = Set<AnyCancellable>()
    private let authService = AuthService.shared
    private let profileService = ProfileService.shared
    private let supabaseService = SupabaseService.shared
    private var isSigningOut = false
    private let lastKnownAuthStateKey = "last_known_auth_state"
    private var hasInitializedFromCache = false
    
    // PHASE 1 OPTIMIZATION: Cache authentication state to avoid repeated checks
    private var hasCheckedInitialSession = false
    private var cachedAuthState: AuthState?
    
    init() {
        // Initialize from last known state to avoid login flash on startup
        if let cached = UserDefaults.standard.string(forKey: lastKnownAuthStateKey) {
            switch cached {
            case "complete":
                self.authState = .complete
                self.isAuthenticated = true
            case "onboardingProfile":
                self.authState = .onboardingProfile
            case "onboardingPlatform":
                self.authState = .onboardingPlatform
            case "onboardingNotifications":
                self.authState = .onboardingNotifications
            case "onboardingWelcome":
                self.authState = .onboardingWelcome
            case "signedOut":
                self.authState = .signedOut
            default:
                break
            }
            hasInitializedFromCache = true
        }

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
                            // Identify user in PostHog once we have a session
                            let distinctId = session.user.id.uuidString
                            var properties: [String: Any] = [:]
                            if let profile = self.user {
                                properties["username"] = profile.username ?? ""
                                properties["display_name"] = profile.displayName ?? ""
                                properties["primary_music_platform"] = profile.primary_music_platform ?? ""
                                properties["created_at"] = profile.created_at ?? ""
                                properties["is_admin"] = profile.is_admin ?? false
                                properties["tastemaker"] = profile.tastemaker ?? false
                            }
                            properties["app_version"] = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
                            properties["device_model"] = UIDevice.current.model
                            properties["system_version"] = UIDevice.current.systemVersion
                            // Identify with properties (unlabeled first param in v3)
                            PostHogSDK.shared.identify(distinctId, userProperties: properties)
                        }
                    case .signedOut:
                        self.authService.session = nil
                        if self.isSigningOut {
                            self.isSigningOut = false
                            self.updateLastKnownAuthState(.signedOut)
                            self.authState = .signedOut
                            PostHogSDK.shared.reset()
                        } else {
                            Task {
                                await self.authService.restoreSession()
                                await MainActor.run {
                                    if self.authService.getCurrentSession() != nil {
                                        return
                                    }
                                    if self.authState == .signedOut, let cached = UserDefaults.standard.string(forKey: self.lastKnownAuthStateKey) {
                                        switch cached {
                                        case "complete": self.authState = .complete
                                        case "onboardingProfile": self.authState = .onboardingProfile
                                        case "onboardingPlatform": self.authState = .onboardingPlatform
                                        case "onboardingNotifications": self.authState = .onboardingNotifications
                                        case "onboardingWelcome": self.authState = .onboardingWelcome
                                        default: break
                                        }
                                    }
                                    self.error = "Your session needs refresh. Please retry; you won't be logged out."
                                }
                            }
                        }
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
        
        // Prefer cached auth state for UI continuity while we restore in background
        if let cachedState = cachedAuthState, !hasInitializedFromCache {
            await MainActor.run {
                self.authState = cachedState
                if cachedState == .complete {
                    self.isAuthenticated = true
                }
            }
        }

        if let _ = authService.session {
            await MainActor.run {
                self.isAuthenticated = true
            }
            await checkOnboardingStateOptimized()
        } else {
            // Attempt a restore synchronously; do not mark signedOut on failure
            await authService.restoreSession()
            if authService.getCurrentSession() != nil {
                await MainActor.run { self.isAuthenticated = true }
                await checkOnboardingStateOptimized()
            } else {
                // Keep user in-app: end loading but retain last known state; do not set signedOut
                await MainActor.run {
                    self.isLoadingOnboarding = false
                    if let cached = UserDefaults.standard.string(forKey: self.lastKnownAuthStateKey) {
                        switch cached {
                        case "complete":
                            self.authState = .complete
                            self.isAuthenticated = true
                        case "onboardingProfile": self.authState = .onboardingProfile
                        case "onboardingPlatform": self.authState = .onboardingPlatform
                        case "onboardingNotifications": self.authState = .onboardingNotifications
                        case "onboardingWelcome": self.authState = .onboardingWelcome
                        default: break
                        }
                    }
                }
            }
        }
        
        hasCheckedInitialSession = true
    }
    
    // Server-truth onboarding state checking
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
                // Analytics: ensure identify after profile is available so person properties populate
                if let uid = self.authService.session?.user.id {
                    var properties: [String: Any] = [:]
                    properties["username"] = profile.username ?? ""
                    properties["display_name"] = profile.displayName ?? ""
                    properties["primary_music_platform"] = profile.primary_music_platform ?? ""
                    properties["created_at"] = profile.created_at ?? ""
                    properties["is_admin"] = profile.is_admin ?? false
                    properties["tastemaker"] = profile.tastemaker ?? false
                    properties["app_version"] = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
                    properties["device_model"] = UIDevice.current.model
                    properties["system_version"] = UIDevice.current.systemVersion
                    PostHogSDK.shared.identify(uid.uuidString, userProperties: properties)
                }
            }
            
            // Route based on server-truth fields
            if profile.onboarding_completed == true {
                await MainActor.run {
                    self.isLoadingOnboarding = false
                    self.authState = .complete
                    self.cachedAuthState = .complete
                    self.updateLastKnownAuthState(.complete)
                }
                return
            }
            let step = profile.onboarding_step ?? "profile"
            let state: AuthState
            switch step {
            case "profile": state = .onboardingProfile
            case "platform": state = .onboardingPlatform
            case "genres": state = .onboardingNotifications
            case "review_album": state = .onboardingWelcome
            default: state = .onboardingProfile
            }
            await MainActor.run {
                self.isLoadingOnboarding = false
                self.authState = state
                self.cachedAuthState = state
                self.updateLastKnownAuthState(state)
            }
            return
            
        } catch {
            let nsError = error as NSError
            if nsError.domain == "ProfileService" && nsError.code == 404 {
                // The auth session exists but the profile row is gone (deleted account)
                // Best recovery: hard-sign-out and route to login
                try? await authService.signOut()
                await MainActor.run {
                    self.isLoadingOnboarding = false
                    self.isAuthenticated = false
                    self.user = nil
                    self.authState = .signedOut
                    self.cachedAuthState = .signedOut
                    self.updateLastKnownAuthState(.signedOut)
                }
            } else {
                // Transient error: keep the user in-app and allow retry
                await MainActor.run {
                    self.isLoadingOnboarding = false
                    self.error = "We couldn't load your profile. Please retry shortly."
                }
            }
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
        await MainActor.run {
            self.authState = .onboardingPlatform
            self.cachedAuthState = .onboardingPlatform
        }
    }
    
    // Continue from loading screen to welcome slides
    func continueFromLoading() async {
        await MainActor.run {
            self.authState = .onboardingWelcome
            self.cachedAuthState = .onboardingWelcome
            self.updateLastKnownAuthState(.onboardingWelcome)
        }
    }
    
    // Call this after platform connection
    func didConnectPlatform() async {
        await MainActor.run {
            self.authState = .onboardingNotifications
            self.cachedAuthState = .onboardingNotifications
            self.updateLastKnownAuthState(.onboardingNotifications)
        }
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
                let errorMessage = error.localizedDescription
                let indicatesConfirmation = errorMessage.contains("Email confirmation might be required")
                await MainActor.run {
                    self.isLoading = false
                    if indicatesConfirmation {
                        self.pendingSignupEmail = email
                        self.emailConfirmationResent = false
                        self.error = "Check your email to confirm your account. After confirming, return to the app."
                    } else if let authError = error as? AuthError {
                        self.error = authError.localizedDescription
                    } else {
                        self.error = errorMessage
                    }
                }
            }
        }
    }

    func resendConfirmationEmail() {
        guard let email = pendingSignupEmail, !email.isEmpty else { return }
        isLoading = true
        error = nil
        emailConfirmationResent = false
        Task {
            do {
                try await authService.resendConfirmationEmail(to: email)
                await MainActor.run {
                    self.isLoading = false
                    self.emailConfirmationResent = true
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.emailConfirmationResent = false
                    self.error = "We couldn't resend the confirmation email. Please try again."
                }
            }
        }
    }

    func cancelPendingSignup() {
        pendingSignupEmail = nil
        emailConfirmationResent = false
        error = nil
    }

    func returnToLoginPrefillingEmail() {
        if let email = pendingSignupEmail { loginPrefillEmail = email }
        pendingSignupEmail = nil
        emailConfirmationResent = false
        error = nil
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
                await MainActor.run { self.isSigningOut = true }
                try await authService.signOut()
                await MainActor.run {
                    self.isAuthenticated = false
                    self.authState = .signedOut
                    self.user = nil
                    self.updateLastKnownAuthState(.signedOut)
                    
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
    
    func selectOther() {
        Task {
            try? await ProfileService.shared.updateOnboardingStep("genres")
            await MainActor.run {
                self.authState = .onboardingNotifications
                self.cachedAuthState = .onboardingNotifications
            }
        }
    }
    
    func continueAsPlatformlessUser(preferredPlatform: String?) {
        Task {
            // Update platform preference or clear connections in the background
            Task.detached(priority: .background) {
                if let platform = preferredPlatform, !platform.isEmpty {
                    await self.authService.setPrimaryMusicPlatform(platform)
                } else {
                    await self.authService.clearAllPlatformConnections()
                }
            }
            try? await ProfileService.shared.updateOnboardingStep("genres")
            await MainActor.run {
                self.authState = .onboardingNotifications
                self.cachedAuthState = .onboardingNotifications
            }
        }
    }
    
    /// Public method to clear all platform connections (for testing/debugging)
    func clearAllPlatformConnections() async {
        await authService.clearAllPlatformConnections()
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
                            // Advance to genres step after connect
                            self.authState = .onboardingNotifications
                        }
                        try? await ProfileService.shared.updateOnboardingStep("genres")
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
    
    // Complete onboarding flow (called after notification permission step)
    func completeOnboarding() {
        Task {
            await MainActor.run {
                self.authState = .onboardingWelcome
                self.cachedAuthState = .onboardingWelcome
            }
            
        }
    }
    
    // Complete welcome slides and finish onboarding
    func completeWelcomeSlides() {
        Task {
            guard let uid = self.authService.session?.user.id else { return }
            // Update DB flag and cache locally in background
            Task.detached(priority: .background) {
                // Supabase update – ignore failure silently
                try? await SupabaseService.shared.client
                    .from("profiles")
                    .update(["onboarding_completed": true])
                    .eq("id", value: uid)
                    .execute()
                // Local cache
                UserDefaults.standard.set(true, forKey: "onboarding_completed_\(uid.uuidString)")
            }
            await MainActor.run {
                self.authState = .complete
                self.cachedAuthState = .complete
                // Analytics: onboarding completed
                Analytics.shared.capture(.onboardingCompleted)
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
                        // Don't complete onboarding here - let didConnectPlatform() handle the next step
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
            return
        }
        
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

    // MARK: - Helpers
    private func updateLastKnownAuthState(_ state: AuthState) {
        let value: String
        switch state {
        case .complete: value = "complete"
        case .onboardingProfile: value = "onboardingProfile"
        case .onboardingPlatform: value = "onboardingPlatform"
        case .onboardingNotifications: value = "onboardingNotifications"
        case .onboardingWelcome: value = "onboardingWelcome"
        case .signedOut: value = "signedOut"
        }
        UserDefaults.standard.set(value, forKey: lastKnownAuthStateKey)
    }
} 
