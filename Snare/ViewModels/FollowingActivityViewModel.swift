import Foundation
import Combine
import Supabase

@MainActor
final class FollowingActivityViewModel: ObservableObject {
    @Published var listeningHistory: [ListeningHistory] = []
    @Published var isLoading = false
    @Published var error: String?
    
    private let supabaseService = SupabaseService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        loadFollowingActivity()
        
        // Observe following relationship changes to refresh activity
        NotificationCenter.default.addObserver(forName: .friendsDataChanged, object: nil, queue: .main) { [weak self] _ in
            self?.refreshActivity()
        }
        
        // Observe when the following users list is updated
        NotificationCenter.default.addObserver(forName: .followingUsersUpdated, object: nil, queue: .main) { [weak self] _ in
            self?.refreshActivity()
        }
        
        // Observe review creation/deletion to refresh activity
        NotificationCenter.default.addObserver(forName: .reviewCreated, object: nil, queue: .main) { [weak self] _ in
            self?.refreshActivity()
        }
        
        NotificationCenter.default.addObserver(forName: .reviewDeleted, object: nil, queue: .main) { [weak self] _ in
            self?.refreshActivity()
        }
        
        // Observe repost creation/deletion to refresh activity
        NotificationCenter.default.addObserver(forName: .repostCreated, object: nil, queue: .main) { [weak self] _ in
            self?.refreshActivity()
        }
        
        NotificationCenter.default.addObserver(forName: .repostDeleted, object: nil, queue: .main) { [weak self] _ in
            self?.refreshActivity()
        }
        
        // Observe listening history changes
        NotificationCenter.default.addObserver(forName: .listeningHistoryDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.refreshActivity()
        }
    }
    
    func refreshActivity() {
        loadFollowingActivity()
    }
    
    private func loadFollowingActivity() {
        Task {
            do {
                isLoading = true
                error = nil
                
                // First, sync local user's history
                try await listeningHistoryService.syncAllPlatforms()
                
                // Then fetch the activity of users we are following
                let historyEntries = try await supabaseService.fetchFollowingListeningActivity()
                await MainActor.run {
                    self.listeningHistory = historyEntries.sorted(by: { $0.timestamp > $1.timestamp })
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.error = "Failed to load activity: \(error.localizedDescription)"
                    self.isLoading = false
                }
            }
        }
    }
} 