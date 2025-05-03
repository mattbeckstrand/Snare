import SwiftUI
import Combine

@MainActor
class AuthViewModel: ObservableObject {
    @Published var isAuthenticated = false
    @Published var user: User?
    @Published var error: String?
    @Published var availableMusicPlatforms: [MusicPlatform] = []
    @Published var selectedPlatform: MusicPlatform?
    @Published var platformConnections: [PlatformConnection] = []
    @Published var isConnectingPlatform = false
    
    enum AuthState {
        case signedOut
        case signedIn
        case onboarding
        case connectingPlatform
        case complete
    }
    
    @Published var authState: AuthState = .signedOut
    
    private var cancellables = Set<AnyCancellable>()
    private let supabaseService = SupabaseService.shared
    
    init() {
        checkCurrentUser()
    }
    
    func checkCurrentUser() {
        if let session = supabaseService.getCurrentSession() {
            self.isAuthenticated = true
            fetchUserProfile()
        } else {
            self.isAuthenticated = false
            self.user = nil
            self.authState = .signedOut
        }
    }
    
    func signIn(email: String, password: String) {
        supabaseService.signIn(email: email, password: password)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.error = error.localizedDescription
                }
            } receiveValue: { [weak self] _ in
                self?.isAuthenticated = true
                self?.fetchUserProfile()
            }
            .store(in: &cancellables)
    }
    
    func signUp(email: String, password: String, username: String) {
        supabaseService.signUp(email: email, password: password, username: username)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.error = error.localizedDescription
                }
            } receiveValue: { [weak self] _ in
                self?.isAuthenticated = true
                self?.authState = .onboarding
                self?.fetchUserProfile()
                self?.fetchAvailableMusicPlatforms()
            }
            .store(in: &cancellables)
    }
    
    func signOut() {
        supabaseService.signOut()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.error = error.localizedDescription
                }
            } receiveValue: { [weak self] _ in
                self?.isAuthenticated = false
                self?.user = nil
                self?.authState = .signedOut
                self?.selectedPlatform = nil
                self?.platformConnections = []
            }
            .store(in: &cancellables)
    }
    
    private func fetchUserProfile() {
        supabaseService.fetchCurrentUserProfile()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.error = error.localizedDescription
                }
            } receiveValue: { [weak self] user in
                self?.user = user
                
                // Check if user has a primary music platform set
                if user.primaryMusicPlatformID != nil {
                    self?.authState = .complete
                    self?.fetchUserPlatformConnections()
                } else if self?.authState != .onboarding {
                    // If they're authenticated but have no platform, show onboarding
                    self?.authState = .onboarding
                    self?.fetchAvailableMusicPlatforms()
                }
            }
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
        
        self.authState = .connectingPlatform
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
        if url.scheme == "snare" {
            // Handle Spotify callback
            SpotifyAuthService.shared.handleCallback(url: url)
                .flatMap { code in
                    return SpotifyAuthService.shared.exchangeCodeForToken(code: code)
                }
                .receive(on: DispatchQueue.main)
                .sink { [weak self] completion in
                    self?.isConnectingPlatform = false
                    
                    if case .failure(let error) = completion {
                        self?.error = error.localizedDescription
                        self?.authState = .onboarding
                    }
                } receiveValue: { [weak self] tokenResponse in
                    guard let self = self, let platform = self.selectedPlatform else { return }
                    
                    // Save tokens to Keychain
                    if let refreshToken = tokenResponse.refreshToken {
                        SpotifyAuthService.shared.saveTokens(
                            accessToken: tokenResponse.accessToken,
                            refreshToken: refreshToken
                        )
                    }
                    
                    // Create a mock platform connection
                    let mockConnection = PlatformConnection(
                        id: UUID().uuidString,
                        userID: self.user?.id ?? "mock-user-id",
                        platformID: platform.id,
                        platform: platform,
                        accessToken: tokenResponse.accessToken,
                        refreshToken: tokenResponse.refreshToken,
                        tokenExpiresAt: Date().addingTimeInterval(TimeInterval(tokenResponse.expiresIn)),
                        isActive: true,
                        createdAt: Date(),
                        updatedAt: Date()
                    )
                    
                    // Add to our collection
                    self.platformConnections.append(mockConnection)
                    
                    // Set this as the primary platform
                    self.supabaseService.updatePrimaryMusicPlatform(platformID: platform.id)
                        .receive(on: DispatchQueue.main)
                        .sink { completion in
                            if case .failure(let error) = completion {
                                self.error = error.localizedDescription
                                self.authState = .onboarding
                            }
                        } receiveValue: { user in
                            self.user = user
                            self.authState = .complete
                            
                            // Optionally start syncing music history in the background
                            self.syncMusicHistory()
                        }
                        .store(in: &self.cancellables)
                }
                .store(in: &cancellables)
        }
    }
    
    private func mockConnectToPlatform(platform: MusicPlatform) {
        // Use a mock auth code (no need to store it)
        // let mockAuthCode = "mock-auth-code-\(UUID().uuidString)"
        
        // Add logging to help debug
        print("Starting mock platform connection for: \(platform.name)")
        
        // For demo purposes: bypass the normal flow and directly set app state
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            print("Setting auth state directly to complete")
            guard let self = self else { return }
            
            // Create mock user with platform ID set
            let updatedUser = User(
                id: self.user?.id ?? "mock-user-id",
                username: self.user?.username ?? "musiclover",
                displayName: self.user?.displayName ?? "Music Lover",
                avatarUrl: self.user?.avatarUrl,
                bio: self.user?.bio ?? "I love music!",
                primaryMusicPlatformID: platform.id,
                createdAt: self.user?.createdAt ?? Date().addingTimeInterval(-3600 * 24 * 30)
            )
            
            // Update state
            self.user = updatedUser
            self.isConnectingPlatform = false
            self.authState = .complete
            
            // Create mock platform connection
            let mockConnection = PlatformConnection(
                id: UUID().uuidString,
                userID: self.user?.id ?? "mock-user-id",
                platformID: platform.id,
                platform: platform,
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
        
        /* Commenting out the original implementation
        supabaseService.connectToMusicPlatform(platformID: platform.id, authCode: mockAuthCode)
            .receive(on: DispatchQueue.main)
            .flatMap { [weak self] connection -> AnyPublisher<User, Error> in
                guard let self = self else {
                    return Fail(error: NSError(domain: "AuthViewModel", code: 0, userInfo: [NSLocalizedDescriptionKey: "Self is nil"]))
                        .eraseToAnyPublisher()
                }
                
                // Add the connection to our local array
                self.platformConnections.append(connection)
                
                // Set this as the primary platform
                return self.supabaseService.updatePrimaryMusicPlatform(platformID: platform.id)
            }
            .sink { [weak self] completion in
                self?.isConnectingPlatform = false
                
                if case .failure(let error) = completion {
                    self?.error = error.localizedDescription
                    self?.authState = .onboarding
                }
            } receiveValue: { [weak self] user in
                self?.user = user
                self?.authState = .complete
                
                // Optionally start syncing music history in the background
                self?.syncMusicHistory()
            }
            .store(in: &cancellables)
        */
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
} 