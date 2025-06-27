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
            friends = try await SupabaseService.shared.fetchFriendsAsync()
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
            friendHistory = try await SupabaseService.shared.fetchUserListeningHistoryAsync(userID: friend.id)
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }
} 
