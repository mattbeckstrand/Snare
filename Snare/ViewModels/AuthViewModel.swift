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
    @Published var isLoading = false
    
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
        checkExistingSession()
    }
    
    private func checkExistingSession() {
        if supabaseService.getCurrentSession() != nil {
            isAuthenticated = true
        }
    }
    
    func signIn(email: String, password: String) {
        isLoading = true
        error = nil
        
        supabaseService.signIn(email: email, password: password)
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        self?.error = error.localizedDescription
                    }
                },
                receiveValue: { [weak self] _ in
                    self?.isAuthenticated = true
                }
            )
            .store(in: &cancellables)
    }
    
    func signUp(email: String, password: String, username: String) {
        isLoading = true
        error = nil
        
        supabaseService.signUp(email: email, password: password, username: username)
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        self?.error = error.localizedDescription
                    }
                },
                receiveValue: { [weak self] _ in
                    self?.isAuthenticated = true
                }
            )
            .store(in: &cancellables)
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
        // Handle OAuth callback from Spotify
        if url.scheme == "snare" {
            let components = URLComponents(url: url, resolvingAgainstBaseURL: true)
            if let code = components?.queryItems?.first(where: { $0.name == "code" })?.value,
               let platform = selectedPlatform {
                // Process the OAuth code
                print("Received OAuth code: \(code)")
                
                supabaseService.connectToMusicPlatform(platformID: platform.id, authCode: code)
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
            
            // Create mock user with platform ID set
            if let currentUser = self.user {
                let updatedUser = User(
                    id: currentUser.id,
                    username: currentUser.username,
                    displayName: currentUser.displayName,
                    avatarUrl: currentUser.avatarUrl,
                    bio: currentUser.bio ?? "I love music!",
                    primaryMusicPlatformID: platform.id,
                    createdAt: currentUser.createdAt
                )
                
                // Update state
                self.user = updatedUser
                self.isConnectingPlatform = false
                self.authState = .complete
                
                // Create mock platform connection
                let mockConnection = PlatformConnection(
                    id: UUID().uuidString,
                    userID: currentUser.id,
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
} 