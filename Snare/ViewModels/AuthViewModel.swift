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
    private let supabaseService = SupabaseService.shared
    
    init() {
        checkExistingSession()
    }
    
    private func checkExistingSession() {
        print("[DEBUG] checkExistingSession: called")
        if supabaseService.getCurrentSession() != nil {
            isAuthenticated = true
            Task { await self.checkOnboardingState() }
        } else {
            isAuthenticated = false
            authState = .signedOut
            user = nil
        }
    }
    
    // Check onboarding state after login/signup
    func checkOnboardingState() async {
        await MainActor.run { self.isLoadingOnboarding = true }
        defer { Task { @MainActor in self.isLoadingOnboarding = false } }
        do {
            let profile = try await supabaseService.fetchCurrentUserProfileAsync()
            self.user = profile
            // If missing provider, go to provider selection
            if profile.provider == nil || profile.provider?.isEmpty == true {
                await MainActor.run { self.authState = .onboardingPlatform }
                print("[DEBUG] checkOnboardingState: onboardingPlatform (missing provider)")
                return
            }
            // If missing display name or other required info, go to profile creation
            if profile.display_name == nil || profile.display_name?.isEmpty == true {
                await MainActor.run { self.authState = .onboardingProfile }
                print("[DEBUG] checkOnboardingState: onboardingProfile (missing display_name)")
                return
            }
            // If all required info is present, go to main app
            await MainActor.run { self.authState = .complete }
            print("[DEBUG] checkOnboardingState: forced complete (testing mode)")
            return
        } catch {
            let errorString = (error as NSError).localizedDescription
            if errorString.contains("User not found") {
                // Always use a valid UUID string for the profile ID
                let userIdAny = supabaseService.session?.user.id
                let userIdString: String
                if let uuid = userIdAny as? UUID {
                    userIdString = uuid.uuidString
                } else if let str = userIdAny as? String {
                    userIdString = str
                } else {
                    userIdString = UUID().uuidString
                }
                print("[DEBUG] No profile found, creating one for user id: \(userIdString)")
                let newProfile = Profile(
                    id: userIdString,
                    username: "user_\(userIdString.prefix(8))",
                    display_name: nil,
                    avatar_url: nil,
                    bio: nil,
                    created_at: ISO8601DateFormatter().string(from: Date()),
                    theme_preference: nil,
                    notification_settings: nil,
                    privacy_settings: nil,
                    website_links: nil,
                    name: nil,
                    photo_url: nil,
                    provider: nil,
                    password: nil
                )
                do {
                    try await supabaseService.createProfile(newProfile)
                    print("[DEBUG] Created new profile for user id: \(userIdString)")
                    // Fetch again and proceed
                    let profile = try await supabaseService.fetchCurrentUserProfileAsync()
                    self.user = profile
                    // Route to provider selection first
                    if profile.provider == nil || profile.provider?.isEmpty == true {
                        await MainActor.run { self.authState = .onboardingPlatform }
                        print("[DEBUG] checkOnboardingState: onboardingPlatform (after profile creation)")
                        return
                    }
                    if profile.display_name == nil || profile.display_name?.isEmpty == true {
                        await MainActor.run { self.authState = .onboardingProfile }
                        print("[DEBUG] checkOnboardingState: onboardingProfile (after profile creation)")
                        return
                    }
                    await MainActor.run { self.authState = .complete }
                    print("[DEBUG] checkOnboardingState: complete (after profile creation)")
                } catch {
                    await MainActor.run {
                        self.error = "Failed to create profile. Please try again."
                        self.authState = .signedOut
                    }
                    print("[DEBUG] checkOnboardingState: error creating profile: \(error.localizedDescription)")
                }
            } else {
                await MainActor.run {
                    self.error = error.localizedDescription
                    self.authState = .signedOut
                }
                print("[DEBUG] checkOnboardingState: error: \(error.localizedDescription)")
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
        print("[DEBUG] signIn: starting sign in for \(email)")
        supabaseService.signIn(email: email, password: password)
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        let message = Self.parseSupabaseError(error)
                        self?.error = message
                        print("[DEBUG] signIn error: \(message)")
                    }
                },
                receiveValue: { [weak self] _ in
                    self?.isAuthenticated = true
                    print("[DEBUG] signIn: success, will check onboarding state after delay")
                    // Add a delay to ensure session is set
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        if SupabaseService.shared.session != nil {
                            print("[DEBUG] Session is set, checking onboarding state")
                            Task { await self?.checkOnboardingState() }
                        } else {
                            print("[DEBUG] Session is NOT set, skipping onboarding check")
                        }
                    }
                }
            )
            .store(in: &cancellables)
    }
    
    func signUp(email: String, password: String, username: String) {
        isLoading = true
        error = nil
        supabaseService.signUp(email: email, password: password)
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        let message = Self.parseSupabaseError(error)
                        self?.error = message
                        print("[DEBUG] signUp error: \(message)")
                    }
                },
                receiveValue: { [weak self] _ in
                    self?.isAuthenticated = true
                    Task { await self?.checkOnboardingState() }
                }
            )
            .store(in: &cancellables)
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
        isLoading = true
        error = nil
        
        supabaseService.signOut()
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        self?.error = error.localizedDescription
                    }
                },
                receiveValue: { [weak self] _ in
                    self?.isAuthenticated = false
                }
            )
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
                print("Received OAuth code: \(code)")
                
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
                            self?.syncMusicHistory()
                        }
                    )
                    .store(in: &cancellables)
            }
        }
    }
    
    private func mockConnectToPlatform(platform: MusicPlatform) {
        print("Starting mock platform connection for: \(platform.name)")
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
                self.syncMusicHistory()
            }
        }
    }
    
    func syncMusicHistory() {
        supabaseService.syncMusicPlatformHistory()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    // Handle error silently, as this is a background operation
                    print("Error syncing music history: \(error.localizedDescription)")
                }
            } receiveValue: { _ in
                // Successfully synced music history
                print("Successfully synced music history")
            }
            .store(in: &cancellables)
    }
    
    func refreshSession() async {
        if supabaseService.getCurrentSession() != nil {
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
        print("[DEBUG] retryOnboarding: retrying onboarding/profile fetch")
        self.error = nil
        self.authState = .signedOut
    }
    
    // Set provider and continue onboarding
    func setProviderAndContinue(_ provider: String) async {
        // Always fetch the latest profile before updating
        do {
            let latestProfile = try await SupabaseService.shared.fetchCurrentUserProfileAsync()
            self.user = latestProfile
        } catch {
            print("[DEBUG] Failed to fetch latest profile before updating provider: \(error)")
        }
        guard var user = self.user else { return }
        print("[DEBUG] Profile before setting provider: \(user)")
        user.provider = provider
        print("[DEBUG] Profile after setting provider: \(user)")
        do {
            print("[DEBUG] Updating provider to \(provider) for user id: \(user.id)")
            try await SupabaseService.shared.updateProfile(user)
            print("[DEBUG] Successfully updated provider to \(provider) for user id: \(user.id)")
            await checkOnboardingState()
        } catch {
            print("[DEBUG] Failed to update provider: \(error)")
            await MainActor.run {
                self.error = "Failed to update provider: \(error.localizedDescription)"
            }
        }
    }
} 