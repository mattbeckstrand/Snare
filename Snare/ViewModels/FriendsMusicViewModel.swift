import Foundation

@MainActor
class FriendsMusicViewModel: ObservableObject {
    @Published var friends: [User] = []
    @Published var selectedFriend: User?
    @Published var friendHistory: [ListeningHistory] = []
    @Published var isLoading = false
    @Published var error: String?

    func loadFriends() async {
        isLoading = true
        do {
            friends = try await SupabaseService.shared.fetchFriendsAsync()
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }

    func selectFriend(_ friend: User) async {
        selectedFriend = friend
        isLoading = true
        do {
            friendHistory = try await SupabaseService.shared.fetchUserListeningHistoryAsync(userID: friend.id)
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }
} 