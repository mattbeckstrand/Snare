import SwiftUI
import Combine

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
    
    enum AuthState {
        case signedOut
        case signedIn
        case onboardingProfile
        case onboardingPlatform
        case complete
    }
    
    @Published var authState: AuthState = .signedOut
    
    private var cancellables = Set<AnyCancellable>()
    private let authService = AuthService.shared
    private let profileService = ProfileService.shared
    private let supabaseService = SupabaseService.shared
    
    init() {
        restoreSessionIfNeeded()
        checkExistingSession()
    }
    
    private func restoreSessionIfNeeded() {
        if authService.session == nil {
            if let sessionData = UserDefaults.standard.data(forKey: "supabaseSession") {
                authService.session = sessionData
            }
        }
    }
    
    private func checkExistingSession() {
        // Check if we have a saved session
        if let _ = UserDefaults.standard.string(forKey: "supabase_session") {
            // Session exists, check onboarding state
            checkOnboardingState()
        }
    }
    
    // Check onboarding state after login/signup
    func checkOnboardingState() {
        Task {
            do {
                let profile = try await profileService.fetchCurrentUserProfileAsync()
                if profile != nil {
                    await MainActor.run {
                        self.authState = .complete
                    }
                } else {
                    await MainActor.run {
                        self.authState = .onboardingProfile
                    }
                }
            } catch {
                await MainActor.run {
                    self.authState = .onboardingProfile
                }
            }
        }
    }
    
    // Call this after profile creation
    func didCreateProfile() async {
        await checkOnboardingState()
    }
    
    // Call this after platform connection
    func didConnectPlatform() async {
        await checkOnboardingState()
    }
    
    func signIn(email: String, password: String) {
        isLoading = true
        error = nil
        
        Task {
            do {
                let response = try await authService.signIn(email: email, password: password)
                let user = try? await profileService.fetchCurrentUserProfileAsync()
                await MainActor.run {
                    self.user = user
                    self.isLoading = false
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    if self.user != nil {
                        Task { await self.checkOnboardingState() }
                    }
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
    
    func signUp(email: String, password: String) {
        isLoading = true
        error = nil
        
        Task {
            do {
                let response = try await authService.signUp(email: email, password: password)
                let user = try? await profileService.fetchCurrentUserProfileAsync()
                await MainActor.run {
                    self.user = user
                    self.isLoading = false
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    if self.user != nil {
                        Task { await self.checkOnboardingState() }
                    }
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
        authService.signOut()
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { _ in }, receiveValue: { [weak self] in
                UserDefaults.standard.removeObject(forKey: "supabaseSession")
                self?.isAuthenticated = false
                self?.authState = .signedOut
                self?.user = nil
            })
            .store(in: &cancellables)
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
    
    func fetchUserPlatformConnections() {
        supabaseService.fetchUserPlatformConnections()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.error = error.localizedDescription
                }
            } receiveValue: { [weak self] connections in
                self?.platformConnections = connections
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
                SpotifyAuthService.shared.authorize()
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
                
                supabaseService.connectToMusicPlatform(platformID: platform.id.uuidString, authCode: code)
                    .receive(on: DispatchQueue.main)
                    .sink(
                        receiveCompletion: { [weak self] completion in
                            if case .failure(let error) = completion {
                                self?.error = error.localizedDescription
                                self?.isConnectingPlatform = false
                            }
                        },
                        receiveValue: { [weak self] connection in
                            self?.platformConnections.append(connection)
                            self?.isConnectingPlatform = false
                            self?.authState = .complete
                            self?.syncAllPlatforms()
                        }
                    )
                    .store(in: &cancellables)
            }
        }
    }
    
    private func mockConnectToPlatform(platform: MusicPlatform) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self = self else { return }
            if let currentUser = self.user {
                let updatedUser = Profile(
                    id: currentUser.id,
                    username: currentUser.username,
                    display_name: currentUser.display_name,
                    avatar_url: currentUser.avatar_url,
                    bio: currentUser.bio ?? "I love music!",
                    created_at: currentUser.created_at,
                    theme_preference: currentUser.theme_preference,
                    notification_settings: currentUser.notification_settings,
                    privacy_settings: currentUser.privacy_settings,
                    website_links: currentUser.website_links,
                    name: currentUser.name,
                    photo_url: currentUser.photo_url,
                    provider: platform.id.uuidString,
                    password: currentUser.password
                )
                self.user = updatedUser
                self.isConnectingPlatform = false
                self.authState = .complete
                
                // Create mock platform connection
                let mockConnection = PlatformConnection(
                    id: UUID().uuidString,
                    userId: currentUser.id,
                    platformId: platform.id.uuidString,
                    accessToken: "mock-access-token",
                    refreshToken: "mock-refresh-token",
                    tokenExpiresAt: Date().addingTimeInterval(3600),
                    isActive: true,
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
                let userId = (authService.session as? UserAuth)?.id ?? ""
                let profile = try await profileService.fetchUserProfile(userId: userId)
                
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
                let userId = (authService.session as? UserAuth)?.id ?? ""
                let profile = try await profileService.fetchUserProfile(userId: userId)
                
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
} 