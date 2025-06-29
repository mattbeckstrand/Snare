import Foundation

@MainActor
class FriendsMusicViewModel: ObservableObject {
    @Published var friends: [Profile] = []
    @Published var selectedFriend: Profile?
    @Published var friendHistory: [ListeningHistory] = []
    @Published var isLoading = false
    @Published var error: String?

    func loadFriends() async {
        isLoading = true
        do {
            friends = try await FriendsService.shared.fetchFriends()
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }

    func selectFriend(_ friend: Profile) async {
        selectedFriend = friend
        isLoading = true
        do {
            guard let userId = UUID(uuidString: friend.id) else {
                self.error = "Invalid user ID"
                isLoading = false
                return
            }
            friendHistory = try await SupabaseService.shared.fetchListeningHistory(userId: userId)
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }
} 
