import SwiftUI

struct UserProfileView: View {
    let userID: UUID
    @State private var user: Profile? = nil
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var favoriteSongs: [Song] = []
    @State private var favoriteAlbums: [Album] = []
    @State private var favoriteArtists: [String] = []
    @State private var newComment: String = ""
    @State private var comments: [ProfileComment] = []
    @State private var isLoading = true
    @State private var error: String? = nil
    @EnvironmentObject var authViewModel: AuthViewModel
    
    private var avatarURL: URL? {
        if let user = user, let avatar = user.avatarURL, !avatar.isEmpty {
            return URL(string: avatar)
        }
        return nil
    }
    
    var body: some View {
        VStack(spacing: 24) {
            if isLoading {
                ProgressView("Loading...")
            } else if let user = user {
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
                favoriteArtistsSection
                favoriteSongsSection
                favoriteAlbumsSection
                commentsSection
            } else if let error = error {
                Text(error)
                    .foregroundColor(.red)
            }
        }
        .padding()
        .navigationTitle("Profile")
        .task {
            await loadUser()
        }
    }
    
    @ViewBuilder
    private var avatarSection: some View {
        if let url = avatarURL {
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
            NavigationLink(destination: FollowListView(userId: userID, listType: .followers)) {
                VStack {
                    // TODO: Fetch and display count
                    Text("0").font(.headline)
                    Text("Followers").font(.subheadline)
                }
            }
            
            NavigationLink(destination: FollowListView(userId: userID, listType: .following)) {
                VStack {
                    // TODO: Fetch and display count
                    Text("0").font(.headline)
                    Text("Following").font(.subheadline)
                }
            }
            
            if relationshipStatus != .isSelf {
                relationshipStatusButton
            }
        }
    }
    
    @ViewBuilder
    private var relationshipStatusButton: some View {
        switch relationshipStatus {
        case .following:
            Button("Following") {
                Task {
                    await unfollowUser()
                }
            }
            .buttonStyle(.bordered)
            .tint(.gray)
        case .notFollowing:
            Button("Follow") {
                Task {
                    await followUser()
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
        case .isSelf:
            EmptyView()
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
    private var favoriteArtistsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Favorite Artists")
                .font(.headline)
            if favoriteArtists.isEmpty {
                Text("No favorite artists yet.")
                    .foregroundColor(.secondary)
            } else {
                ForEach(favoriteArtists, id: \.self) { artist in
                    Text(artist)
                        .font(.body)
                }
            }
        }
        .padding(.horizontal)
    }
    
    @ViewBuilder
    private var favoriteSongsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Favorite Songs")
                .font(.headline)
            if favoriteSongs.isEmpty {
                Text("No favorite songs yet.")
                    .foregroundColor(.secondary)
            } else {
                ForEach(favoriteSongs) { song in
                    SongCard(song: song)
                }
            }
        }
        .padding(.horizontal)
    }
    
    @ViewBuilder
    private var favoriteAlbumsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Favorite Albums")
                .font(.headline)
            if favoriteAlbums.isEmpty {
                Text("No favorite albums yet.")
                    .foregroundColor(.secondary)
            } else {
                ForEach(favoriteAlbums) { album in
                    AlbumCard(album: album)
                }
            }
        }
        .padding(.horizontal)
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
    
    private func loadUser() async {
        isLoading = true
        do {
            async let userProfileTask = ProfileService.shared.fetchUserProfile(userId: userID.uuidString)
            async let relationshipStatusTask = RelationshipService.shared.getRelationshipStatus(for: userID)
            async let favoriteArtistsTask = MusicService.shared.getFavoriteArtists(for: userID)
            async let favoriteSongsTask = MusicService.shared.getFavoriteSongs()
            async let favoriteAlbumsTask = MusicService.shared.getFavoriteAlbums()
            async let commentsTask = ProfileService.shared.fetchProfileComments(profileId: userID)
            
            self.user = try await userProfileTask
            self.relationshipStatus = try await relationshipStatusTask
            self.favoriteArtists = try await favoriteArtistsTask
            self.favoriteSongs = try await favoriteSongsTask
            self.favoriteAlbums = try await favoriteAlbumsTask
            self.comments = try await commentsTask
            
            self.isLoading = false
        } catch {
            self.error = error.localizedDescription
            self.isLoading = false
        }
    }
    
    private func postComment() async {
        let trimmed = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            // Get the current user ID for the author
            guard let currentUserId = authViewModel.user?.id else { return }
            
            let commentInsert = ProfileCommentInsert(
                profile_id: userID.uuidString,
                author_id: currentUserId,
                content: trimmed
            )
            
            try await ProfileService.shared.addProfileComment(comment: commentInsert)
            newComment = ""
            comments = try await ProfileService.shared.fetchProfileComments(profileId: userID)
        } catch {
            self.error = error.localizedDescription
        }
    }
    
    private func deleteComment(_ comment: ProfileComment) async {
        do {
            try await ProfileService.shared.deleteProfileComment(commentId: comment.id)
            comments = try await ProfileService.shared.fetchProfileComments(profileId: userID)
        } catch {
            self.error = error.localizedDescription
        }
    }
    
    private func followUser() async {
        do {
            try await RelationshipService.shared.follow(userId: userID)
            relationshipStatus = .following
        } catch {
            self.error = "Error following user: \(error.localizedDescription)"
        }
    }
    
    private func unfollowUser() async {
        do {
            try await RelationshipService.shared.unfollow(userId: userID)
            relationshipStatus = .notFollowing
        } catch {
            self.error = "Error unfollowing user: \(error.localizedDescription)"
        }
    }
}

#Preview {
    UserProfileView(userID: UUID())
} 
