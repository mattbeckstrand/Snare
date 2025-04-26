import Foundation

@MainActor
class FriendsActivityViewModel: ObservableObject {
    @Published var listeningHistory: [ListeningHistoryEntry] = []
    @Published var isLoading = false
    @Published var error: String?
    
    private let supabaseService = SupabaseService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    
    init() {
        loadFriendsActivity()
    }
    
    func loadFriendsActivity() {
        Task {
            do {
                isLoading = true
                error = nil
                
                // First sync our own listening history
                try await listeningHistoryService.syncAllPlatforms()
                
                // Then fetch friends' listening activity
                let history = try await withCheckedThrowingContinuation { continuation in
                    supabaseService.fetchFriendsListeningActivity()
                        .sink(
                            receiveCompletion: { completion in
                                switch completion {
                                case .finished:
                                    break
                                case .failure(let error):
                                    continuation.resume(throwing: error)
                                }
                            },
                            receiveValue: { value in
                                continuation.resume(returning: value)
                            }
                        )
                }
                
                self.listeningHistory = history.sorted(by: { $0.timestamp > $1.timestamp })
                self.isLoading = false
            } catch {
                self.error = error.localizedDescription
                self.isLoading = false
            }
        }
    }
    
    func refreshActivity() {
        loadFriendsActivity()
    }
    
    func refreshActivityAsync() async {
        loadFriendsActivity()
    }
} 