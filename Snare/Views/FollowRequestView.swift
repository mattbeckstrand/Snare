import SwiftUI

extension Notification.Name {
    static let followerCountsChanged = Notification.Name("followerCountsChanged")
}

@MainActor
class FollowRequestViewModel: ObservableObject {
    @Published var followRequests: [Profile] = []
    @Published var isLoading = false
    @Published var error: String?

    private let relationshipService = RelationshipService.shared

    func fetchFollowRequests() async {
        isLoading = true
        error = nil
        do {
            followRequests = try await relationshipService.fetchPendingFollowRequests()
        } catch {
            self.error = "Failed to load follow requests: \(error.localizedDescription)"
        }
        isLoading = false
    }

    func acceptRequest(from user: Profile) async {
        guard let userId = UUID(uuidString: user.id) else { return }
        do {
            try await relationshipService.acceptFollowRequest(from: userId)
            followRequests.removeAll { $0.id == user.id }
            // Notify that follower counts should be refreshed
            NotificationCenter.default.post(name: .followerCountsChanged, object: nil)
        } catch {
            self.error = "Failed to accept request: \(error.localizedDescription)"
        }
    }

    func declineRequest(from user: Profile) async {
        guard let userId = UUID(uuidString: user.id) else { return }
        do {
            try await relationshipService.declineFollowRequest(from: userId)
            followRequests.removeAll { $0.id == user.id }
            // Notify that follower counts should be refreshed
            NotificationCenter.default.post(name: .followerCountsChanged, object: nil)
        } catch {
            self.error = "Failed to decline request: \(error.localizedDescription)"
        }
    }
}

struct FollowRequestView: View {
    @StateObject private var viewModel = FollowRequestViewModel()

    var body: some View {
        NavigationView {
            VStack {
                if viewModel.isLoading {
                    ProgressView()
                } else if let error = viewModel.error {
                    Text(error)
                } else if viewModel.followRequests.isEmpty {
                    Text("No new follow requests.")
                        .foregroundColor(.secondary)
                } else {
                    List(viewModel.followRequests) { user in
                        FollowRequestRow(
                            user: user,
                            onAccept: {
                                Task { await viewModel.acceptRequest(from: user) }
                            },
                            onDecline: {
                                Task { await viewModel.declineRequest(from: user) }
                            }
                        )
                    }
                }
            }
            .navigationTitle("Follow Requests")
            .task {
                await viewModel.fetchFollowRequests()
            }
        }
    }
}

struct FollowRequestRow: View {
    let user: Profile
    let onAccept: () -> Void
    let onDecline: () -> Void

    var body: some View {
        HStack {
            // You can use your existing UserRowView or a similar component here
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

            Button("Accept", action: onAccept)
                .buttonStyle(.borderedProminent)

            Button("Decline", action: onDecline)
                .buttonStyle(.bordered)
                .tint(.gray)
        }
    }
} 