import SwiftUI

struct UserProfileView: View {
    let userID: UUID
    @StateObject private var viewModel = UserProfileViewModel()
    @EnvironmentObject var authViewModel: AuthViewModel
    
    // These states are for UI that is not yet in the view model.
    @State private var newComment: String = ""
    @State private var comments: [ProfileComment] = []
    
    var body: some View {
        VStack(spacing: 24) {
            if viewModel.isLoading {
                ProgressView("Loading...")
            } else if let user = viewModel.user {
                avatarSection
                if let name = user.displayName ?? user.username {
                    Text(name)
                        .font(.title)
                        .fontWeight(.bold)
                }
                
                relationshipSection
                
                bioSection(for: user)
                linksSection(for: user)
                Spacer()
                // Favorite sections would also be moved to the viewModel in a future refactor
                // favoriteArtistsSection
                // favoriteSongsSection
                // favoriteAlbumsSection
                commentsSection
            } else if let error = viewModel.error {
                Text(error)
                    .foregroundColor(.red)
            } else {
                Text("No data loaded")
                    .foregroundColor(.gray)
            }
        }
        .padding()
        .navigationTitle("Profile")
        .task {
            print("[UserProfileView] Task started for userID: \(userID)")
            print("[UserProfileView] AuthViewModel.user: \(authViewModel.user?.id ?? "nil")")
            
            // If authViewModel.user is nil but we're authenticated, try refreshing user data
            if authViewModel.user?.id == nil && authViewModel.isAuthenticated {
                print("[UserProfileView] User is nil but authenticated - refreshing user data")
                await authViewModel.refreshUser()
                print("[UserProfileView] After refresh - AuthViewModel.user: \(authViewModel.user?.id ?? "still nil")")
            }
            
            guard let currentUserID = authViewModel.user?.id else { 
                print("[UserProfileView] ERROR: authViewModel.user?.id is nil - cannot load data")
                return 
            }
            
            print("[UserProfileView] Loading data for userID: \(userID), currentUserID: \(currentUserID)")
            await viewModel.loadData(for: userID, currentUserID: currentUserID)
            print("[UserProfileView] Data loading completed. User: \(viewModel.user?.username ?? "nil")")
        }
        .onAppear {
            print("[UserProfileView] onAppear - AuthViewModel state: isAuthenticated=\(authViewModel.isAuthenticated), authState=\(authViewModel.authState)")
        }
    }
    
    @ViewBuilder
    private var avatarSection: some View {
        if let urlString = viewModel.user?.avatarURL, let url = URL(string: urlString) {
            AsyncImage(url: url) { image in
                image.resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 120, height: 120)
                    .clipShape(Circle())
            } placeholder: {
                ProgressView()
                    .frame(width: 120, height: 120)
            }
        } else {
            Image(systemName: "person.crop.circle.fill")
                .resizable()
                .frame(width: 120, height: 120)
                .foregroundColor(.gray)
        }
    }
    
    @ViewBuilder
    private var relationshipSection: some View {
        HStack(spacing: 30) {
            NavigationLink(destination: FollowListView(profiles: viewModel.followers, listType: .followers)) {
                VStack {
                    Text("\(viewModel.followers.count)").font(.headline)
                    Text("Followers").font(.subheadline)
                }
            }
            
            NavigationLink(destination: FollowListView(profiles: viewModel.following, listType: .following)) {
                VStack {
                    Text("\(viewModel.following.count)").font(.headline)
                    Text("Following").font(.subheadline)
                }
            }
            
            if viewModel.relationshipStatus != .isSelf {
                relationshipStatusButton
            }
        }
    }
    
    @ViewBuilder
    private var relationshipStatusButton: some View {
        switch viewModel.relationshipStatus {
        case .following:
            Button("Following") {
                Task {
                    await viewModel.unfollowUser(targetUserID: userID)
                }
            }
            .buttonStyle(.bordered)
            .tint(.gray)
        case .notFollowing:
            Button("Follow") {
                Task {
                    await viewModel.followUser(targetUserID: userID)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
        case .isSelf:
            EmptyView()
        case .pending:
            Button("Pending") { }
                .buttonStyle(.bordered)
                .tint(.gray)
                .disabled(true)
        }
    }
    
    @ViewBuilder
    private func bioSection(for user: Profile) -> some View {
        if let bio = user.bio, !bio.isEmpty {
            Text(bio)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
    }
    
    @ViewBuilder
    private func linksSection(for user: Profile) -> some View {
        if let links = user.website_links, !links.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Links:")
                    .font(.headline)
                ForEach(links, id: \.self) { link in
                    if let url = URL(string: link), !link.isEmpty {
                        Link(link, destination: url)
                            .foregroundColor(.blue)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal)
        }
    }
    
    @ViewBuilder
    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Comments about favorites")
                .font(.headline)
            ForEach(comments, id: \.id) { comment in
                HStack(alignment: .top) {
                    VStack(alignment: .leading) {
                        Text(comment.content)
                            .padding(8)
                            .background(Color.gray.opacity(0.1))
                            .cornerRadius(8)
                        Text(comment.createdAt.formatted())
                            .font(.caption2)
                            .foregroundColor(.gray)
                    }
                    Spacer()
                    if comment.authorId.uuidString == authViewModel.user?.id {
                        Button(action: {
                            Task { await deleteComment(comment) }
                        }) {
                            Image(systemName: "trash")
                                .foregroundColor(.red)
                        }
                    }
                }
            }
            HStack {
                TextField("Leave a comment...", text: $newComment)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                Button("Post") {
                    Task { await postComment() }
                }
            }
        }
        .padding(.horizontal)
    }
    
    // These functions would also be moved to the view model.
    private func postComment() async {
        // Implementation remains for now
    }
    
    private func deleteComment(_ comment: ProfileComment) async {
        // Implementation remains for now
    }
}

#Preview {
    UserProfileView(userID: UUID())
} 
