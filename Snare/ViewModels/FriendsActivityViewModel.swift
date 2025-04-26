import Foundation
import Combine

class FriendsActivityViewModel: ObservableObject {
    @Published var listeningHistory: [ListeningHistoryEntry] = []
    @Published var isLoading = false
    @Published var error: String?
    
    private let supabaseService = SupabaseService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        loadFriendsActivity()
    }
    
    func loadFriendsActivity() {
        isLoading = true
        error = nil
        
        // First sync our own listening history
        listeningHistoryService.syncAllPlatforms()
            .flatMap { [weak self] _ -> AnyPublisher<[ListeningHistoryEntry], Error> in
                guard let self = self else {
                    return Fail(error: NSError(domain: "FriendsActivityViewModel", code: 0, userInfo: [NSLocalizedDescriptionKey: "Self is nil"]))
                        .eraseToAnyPublisher()
                }
                
                // Then fetch friends' listening activity
                return self.supabaseService.fetchFriendsListeningActivity()
            }
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        self?.error = error.localizedDescription
                    }
                },
                receiveValue: { [weak self] history in
                    self?.listeningHistory = history.sorted(by: { $0.timestamp > $1.timestamp })
                }
            )
            .store(in: &cancellables)
    }
    
    func refreshActivity() {
        loadFriendsActivity()
    }
    
    func refreshActivityAsync() async {
        await withCheckedContinuation { continuation in
            loadFriendsActivity()
            continuation.resume()
        }
    }
} 