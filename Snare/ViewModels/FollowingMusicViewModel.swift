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

    func loadFollowing() async {
        isLoading = true
        do {
            guard let currentUser = authService.session?.user else {
                self.error = "Not logged in"
                isLoading = false
                return
            }
            following = try await relationshipService.fetchFollowing(for: currentUser.id)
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
            userHistory = try await supabaseService.fetchListeningHistory(userId: userId)
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }
} 
