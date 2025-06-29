import Foundation
import Combine

@MainActor
final class FriendsActivityViewModel: ObservableObject {
    @Published var listeningHistory: [ListeningHistory] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published var isSpotifyConnected = false
    @Published var showConnectSpotify = false
    
    private let supabaseService = SupabaseService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private let spotifyService = SpotifyAuthService.shared
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        Task {
            await checkSpotifyConnection()
        }
        loadFriendsActivity()
    }
    
    private func checkSpotifyConnection() async {
        if let _ = try? await spotifyService.getTokens() {
            isSpotifyConnected = true
        } else {
            isSpotifyConnected = false
            showConnectSpotify = true
        }
    }
    
    func connectSpotify() {
        spotifyService.authorize()
    }
    
    func loadFriendsActivity() {
        Task {
            do {
                isLoading = true
                error = nil
                
                // Only try to sync Spotify if we're connected
                if isSpotifyConnected {
                    try await listeningHistoryService.syncAllPlatforms()
                }
                
                // Then fetch friends' listening activity
                let historyEntries = try await supabaseService.fetchFriendsListeningActivityAsync()
                self.listeningHistory = historyEntries.sorted(by: { $0.timestamp > $1.timestamp })
                self.isLoading = false
            } catch {
                if error.localizedDescription.contains("Not authenticated with Spotify") {
                    self.showConnectSpotify = true
                }
                self.error = error.localizedDescription
                self.isLoading = false
            }
        }
    }
    
    func refreshActivity() {
        loadFriendsActivity()
    }
    
    func refreshActivityAsync() async {
        do {
            isLoading = true
            error = nil
            
            // Only try to sync Spotify if we're connected
            if isSpotifyConnected {
                try await listeningHistoryService.syncAllPlatforms()
            }
            
            // Then fetch friends' listening activity
            let historyEntries = try await supabaseService.fetchFriendsListeningActivityAsync()
            self.listeningHistory = historyEntries.sorted(by: { $0.timestamp > $1.timestamp })
            self.isLoading = false
        } catch {
            if error.localizedDescription.contains("Not authenticated with Spotify") {
                self.showConnectSpotify = true
            }
            self.error = error.localizedDescription
            self.isLoading = false
        }
    }
    
    func handleSpotifyCallback(url: URL) {
        Task {
            do {
                let code = try await spotifyService.handleCallbackAsync(url: url)
                let response = try await spotifyService.exchangeCodeForTokenAsync(code: code)
                
                try await spotifyService.saveTokens(
                    accessToken: response.accessToken,
                    refreshToken: response.refreshToken ?? "",
                    expiresIn: response.expiresIn
                )
                self.isSpotifyConnected = true
                self.showConnectSpotify = false
                loadFriendsActivity()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
} 