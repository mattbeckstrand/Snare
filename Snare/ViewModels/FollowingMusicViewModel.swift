import Foundation
import Supabase

@MainActor
class FollowingMusicViewModel: ObservableObject {
    @Published var following: [Profile] = []
    @Published var selectedUser: Profile?
    @Published var userHistory: [ListeningHistory] = []
    @Published var isLoading = false
    @Published var error: String?

    private let relationshipService = RelationshipService.shared
    private let supabaseService = SupabaseService.shared
    private let authService = AuthService.shared
    private let profileService = ProfileService.shared

    init() {
        // Observe profile updates to refresh following list so avatar changes propagate.
        NotificationCenter.default.addObserver(forName: .userProfileUpdated, object: nil, queue: .main) { [weak self] _ in
            Task { await self?.loadFollowing() }
        }
    }

    func loadFollowing() async {
        isLoading = true
        do {
            guard let currentUser = authService.session?.user else {
                self.error = "Not logged in"
                isLoading = false
                return
            }
            var loadedFollowing = try await relationshipService.fetchFollowing(for: currentUser.id)

            let currentProfile = try await profileService.fetchCurrentUserProfileAsync()
            loadedFollowing.removeAll { $0.id == currentProfile.id }
            loadedFollowing.insert(currentProfile, at: 0)

            following = loadedFollowing
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }

    func selectUser(_ user: Profile) async {
        selectedUser = user
        isLoading = true
        do {
            guard let userId = UUID(uuidString: user.id) else {
                self.error = "Invalid user ID"
                isLoading = false
                return
            }
            userHistory = try await supabaseService.fetchListeningHistory(userId: userId, limit: 25)
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }
} 
