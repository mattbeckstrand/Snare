import SwiftUI

@MainActor
class FriendRequestsViewModel: ObservableObject {
    @Published var requests: [Profile] = []
    @Published var isLoading = false
    @Published var error: String?

    private let friendsService = FriendsService.shared

    func fetchRequests() async {
        isLoading = true
        error = nil
        do {
            self.requests = try await friendsService.fetchIncomingRequests()
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }

    func acceptRequest(from user: Profile) async {
        do {
            try await friendsService.acceptFriendRequest(from: UUID(uuidString: user.id)!)
            requests.removeAll { $0.id == user.id }
        } catch {
            self.error = error.localizedDescription
        }
    }

    func rejectRequest(from user: Profile) async {
        do {
            try await friendsService.removeFriend(userId: UUID(uuidString: user.id)!)
            requests.removeAll { $0.id == user.id }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct FriendRequestsView: View {
    @StateObject private var viewModel = FriendRequestsViewModel()

    var body: some View {
        NavigationView {
            VStack {
                if viewModel.isLoading {
                    ProgressView()
                } else if let error = viewModel.error {
                    Text("Error: \(error)")
                } else if viewModel.requests.isEmpty {
                    Text("No incoming friend requests.")
                        .foregroundColor(.gray)
                } else {
                    List(viewModel.requests) { user in
                        RequestRowView(user: user, viewModel: viewModel)
                    }
                }
            }
            .navigationTitle("Friend Requests")
            .onAppear {
                Task {
                    await viewModel.fetchRequests()
                }
            }
        }
    }
}

struct RequestRowView: View {
    let user: Profile
    @ObservedObject var viewModel: FriendRequestsViewModel

    var body: some View {
        HStack {
            // User Info
            if let avatarUrl = user.avatar_url, let url = URL(string: avatarUrl) {
                AsyncImage(url: url) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: { Color.gray }
                .frame(width: 40, height: 40)
                .clipShape(Circle())
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .frame(width: 40, height: 40)
                    .foregroundColor(.gray)
            }
            
            VStack(alignment: .leading) {
                Text(user.display_name ?? user.username ?? "Unknown")
                    .font(.headline)
                Text(user.username ?? "")
                    .font(.subheadline)
                    .foregroundColor(.gray)
            }
            
            Spacer()

            // Action Buttons
            HStack(spacing: 8) {
                Button("Accept") {
                    Task {
                        await viewModel.acceptRequest(from: user)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)

                Button("Decline") {
                    Task {
                        await viewModel.rejectRequest(from: user)
                    }
                }
                .buttonStyle(.bordered)
                .tint(.gray)
            }
        }
    }
} 