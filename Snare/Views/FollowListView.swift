import SwiftUI

struct FollowListView: View {
    let userId: UUID
    let listType: ListType
    
    @StateObject private var viewModel = FollowListViewModel()
    
    enum ListType {
        case followers
        case following
    }
    
    var body: some View {
        VStack {
            if viewModel.isLoading {
                ProgressView()
            } else if let error = viewModel.error {
                Text(error)
            } else {
                List(viewModel.profiles) { profile in
                    NavigationLink(destination: UserProfileView(userID: UUID(uuidString: profile.id)!)) {
                        UserRowView(user: profile)
                    }
                }
            }
        }
        .navigationTitle(listType == .followers ? "Followers" : "Following")
        .task {
            await viewModel.fetchProfiles(for: userId, listType: listType)
        }
    }
}

@MainActor
class FollowListViewModel: ObservableObject {
    @Published var profiles: [Profile] = []
    @Published var isLoading = false
    @Published var error: String?
    
    func fetchProfiles(for userId: UUID, listType: FollowListView.ListType) async {
        isLoading = true
        error = nil
        do {
            switch listType {
            case .followers:
                profiles = try await RelationshipService.shared.fetchFollowers(for: userId)
            case .following:
                profiles = try await RelationshipService.shared.fetchFollowing(for: userId)
            }
        } catch {
            self.error = "Failed to load list: \(error.localizedDescription)"
        }
        isLoading = false
    }
} 