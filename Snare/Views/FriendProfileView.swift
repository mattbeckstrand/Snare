import SwiftUI

struct FriendProfileView: View {
    let userID: UUID
    @State private var user: Profile? = nil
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
        .navigationTitle("Friend Profile")
        .task {
            await loadUser()
        }
    }
    
    @ViewBuilder
    private var avatarSection: some View {
        if let url = avatarURL {
            AsyncImage(url: url) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                Color.gray
            }
            .frame(width: 100, height: 100)
            .clipShape(Circle())
        } else {
            Image(systemName: "person.circle")
                .resizable()
                .frame(width: 100, height: 100)
                .foregroundColor(.gray)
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
            self.user = try await ProfileService.shared.fetchUserProfile(userId: userID.uuidString)
            self.favoriteArtists = try await MusicService.shared.getFavoriteArtists(for: userID)
            self.favoriteSongs = try await MusicService.shared.getFavoriteSongs()
            self.favoriteAlbums = try await MusicService.shared.getFavoriteAlbums()
            self.comments = try await ProfileService.shared.fetchProfileComments(profileId: userID)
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
}

#Preview {
    FriendProfileView(userID: UUID())
} 
