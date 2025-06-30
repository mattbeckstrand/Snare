import SwiftUI

// MARK: - Other User Song Detail View
struct OtherUserSongDetailView: View {
    let song: Song
    let userFavorite: UserFavorite?
    let onDone: () -> Void
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var comments: [ReviewComment] = []
    @State private var newComment: String = ""
    @State private var isLoadingComments = false
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    // Song artwork and info
                    VStack(spacing: 16) {
                        AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color.gray.opacity(0.1))
                                .overlay(
                                    Image(systemName: "music.note")
                                        .font(.system(size: 40))
                                        .foregroundColor(.gray)
                                )
                        }
                        .frame(width: 200, height: 200)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        
                        VStack(spacing: 8) {
                            Text(song.title)
                                .font(.system(size: 24, weight: .bold))
                                .multilineTextAlignment(.center)
                            
                            Text(song.artist)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(.secondary)
                            
                            Text(song.album)
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    // User's review section
                    if let favorite = userFavorite {
                        ReviewDisplayCard(favorite: favorite, itemType: "Song")
                    }
                    
                    // Comments section
                    CommentsSection(
                        reviewId: userFavorite?.id ?? "",
                        comments: $comments,
                        newComment: $newComment,
                        isLoadingComments: $isLoadingComments
                    )
                    .environmentObject(authViewModel)
                }
                .padding(24)
            }
            .navigationTitle("Song Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        onDone()
                    }
                }
            }
        }
        .task {
            if let reviewId = userFavorite?.id {
                await loadComments(for: reviewId)
            }
        }
    }
    
    private func loadComments(for reviewId: String) async {
        isLoadingComments = true
        do {
            comments = try await ReviewCommentService.shared.fetchComments(for: reviewId)
        } catch {
            print("Error loading comments: \(error)")
        }
        isLoadingComments = false
    }
}

// MARK: - Other User Album Detail View
struct OtherUserAlbumDetailView: View {
    let album: Album
    let userFavorite: UserFavorite?
    let onDone: () -> Void
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var comments: [ReviewComment] = []
    @State private var newComment: String = ""
    @State private var isLoadingComments = false
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    // Album artwork and info
                    VStack(spacing: 16) {
                        AsyncImage(url: URL(string: album.artworkUrl)) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color.gray.opacity(0.1))
                                .overlay(
                                    Image(systemName: "square.stack")
                                        .font(.system(size: 40))
                                        .foregroundColor(.gray)
                                )
                        }
                        .frame(width: 200, height: 200)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        
                        VStack(spacing: 8) {
                            Text(album.title)
                                .font(.system(size: 24, weight: .bold))
                                .multilineTextAlignment(.center)
                            
                            Text(album.artist)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    // User's review section
                    if let favorite = userFavorite {
                        ReviewDisplayCard(favorite: favorite, itemType: "Album")
                    }
                    
                    // Comments section
                    CommentsSection(
                        reviewId: userFavorite?.id ?? "",
                        comments: $comments,
                        newComment: $newComment,
                        isLoadingComments: $isLoadingComments
                    )
                    .environmentObject(authViewModel)
                }
                .padding(24)
            }
            .navigationTitle("Album Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        onDone()
                    }
                }
            }
        }
        .task {
            if let reviewId = userFavorite?.id {
                await loadComments(for: reviewId)
            }
        }
    }
    
    private func loadComments(for reviewId: String) async {
        isLoadingComments = true
        do {
            comments = try await ReviewCommentService.shared.fetchComments(for: reviewId)
        } catch {
            print("Error loading comments: \(error)")
        }
        isLoadingComments = false
    }
}

// MARK: - Other User Artist Detail View
struct OtherUserArtistDetailView: View {
    let artist: String
    let userFavorite: UserFavorite?
    let onDone: () -> Void
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var comments: [ReviewComment] = []
    @State private var newComment: String = ""
    @State private var isLoadingComments = false
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    // Artist info
                    VStack(spacing: 16) {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color.gray.opacity(0.1))
                            .frame(width: 200, height: 200)
                            .overlay(
                                Image(systemName: "person.2.fill")
                                    .font(.system(size: 60))
                                    .foregroundColor(.gray)
                            )
                        
                        Text(artist)
                            .font(.system(size: 24, weight: .bold))
                            .multilineTextAlignment(.center)
                    }
                    
                    // User's review section
                    if let favorite = userFavorite {
                        ReviewDisplayCard(favorite: favorite, itemType: "Artist")
                    }
                    
                    // Comments section
                    CommentsSection(
                        reviewId: userFavorite?.id ?? "",
                        comments: $comments,
                        newComment: $newComment,
                        isLoadingComments: $isLoadingComments
                    )
                    .environmentObject(authViewModel)
                }
                .padding(24)
            }
            .navigationTitle("Artist Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        onDone()
                    }
                }
            }
        }
        .task {
            if let reviewId = userFavorite?.id {
                await loadComments(for: reviewId)
            }
        }
    }
    
    private func loadComments(for reviewId: String) async {
        isLoadingComments = true
        do {
            comments = try await ReviewCommentService.shared.fetchComments(for: reviewId)
        } catch {
            print("Error loading comments: \(error)")
        }
        isLoadingComments = false
    }
}

// MARK: - Shared Components

struct ReviewDisplayCard: View {
    let favorite: UserFavorite
    let itemType: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(favorite.user?.username ?? "User")'s Review")
                    .font(.system(size: 18, weight: .semibold))
                Spacer()
                if let rating = favorite.rating {
                    HStack(spacing: 2) {
                        ForEach(0..<5) { index in
                            Image(systemName: index < rating ? "star.fill" : "star")
                                .font(.system(size: 12))
                                .foregroundColor(index < rating ? .yellow : .gray.opacity(0.3))
                        }
                    }
                }
            }
            
            if let review = favorite.review, !review.isEmpty {
                Text(review)
                    .font(.system(size: 16))
                    .foregroundColor(.primary)
                    .padding(16)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(12)
            }
            
            Text("Added \(favorite.createdAt.formatted(.relative(presentation: .named)))")
                .font(.system(size: 12))
                .foregroundColor(.gray)
        }
        .padding(16)
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
        )
    }
}

struct CommentsSection: View {
    let reviewId: String
    @Binding var comments: [ReviewComment]
    @Binding var newComment: String
    @Binding var isLoadingComments: Bool
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Comments")
                    .font(.system(size: 18, weight: .semibold))
                Spacer()
                Text("\(comments.count)")
                    .font(.system(size: 14))
                    .foregroundColor(.gray)
            }
            
            // Comments list
            if isLoadingComments {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else if comments.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "bubble.left")
                        .font(.system(size: 24))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No comments yet")
                        .font(.system(size: 14))
                        .foregroundColor(.gray)
                    Text("Be the first to comment on this review!")
                        .font(.system(size: 12))
                        .foregroundColor(.gray.opacity(0.7))
                }
                .padding(.vertical, 20)
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(comments) { comment in
                        CommentCard(comment: comment) {
                            // Remove comment from list
                            if let index = comments.firstIndex(where: { $0.id == comment.id }) {
                                comments.remove(at: index)
                            }
                        }
                        .environmentObject(authViewModel)
                    }
                }
            }
            
            // Add comment field
            if !reviewId.isEmpty {
                VStack(spacing: 8) {
                    Divider()
                    
                    HStack {
                        TextField("Add a comment...", text: $newComment, axis: .vertical)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .font(.system(size: 14))
                        
                        Button("Post") {
                            Task {
                                await postComment()
                            }
                        }
                        .disabled(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.blue)
                    }
                }
            }
        }
        .padding(16)
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
        )
    }
    
    private func postComment() async {
        let commentText = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !commentText.isEmpty else { return }
        
        do {
            let newCommentObj = try await ReviewCommentService.shared.addComment(
                reviewId: reviewId,
                content: commentText
            )
            comments.append(newCommentObj)
            newComment = ""
        } catch {
            print("Error posting comment: \(error)")
        }
    }
}

struct CommentCard: View {
    let comment: ReviewComment
    let onDelete: () -> Void
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showDeleteAlert = false
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ProfileAvatar.small(avatarUrl: comment.author?.avatarURL)
            
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(comment.author?.username ?? "Unknown")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    Spacer()
                    
                    Text(comment.createdAt.formatted(.relative(presentation: .named)))
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                    
                    if comment.authorId.uuidString == authViewModel.user?.id {
                        Button(action: {
                            showDeleteAlert = true
                        }) {
                            Image(systemName: "trash")
                                .font(.system(size: 12))
                                .foregroundColor(.red)
                        }
                    }
                }
                
                Text(comment.content)
                    .font(.system(size: 14))
                    .foregroundColor(.primary)
            }
        }
        .padding(12)
        .background(Color.gray.opacity(0.05))
        .cornerRadius(8)
        .alert("Delete Comment", isPresented: $showDeleteAlert) {
            Button("Delete", role: .destructive) {
                Task {
                    await deleteComment()
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Are you sure you want to delete this comment?")
        }
    }
    
    private func deleteComment() async {
        do {
            try await ReviewCommentService.shared.deleteComment(commentId: comment.id)
            onDelete()
        } catch {
            print("Error deleting comment: \(error)")
        }
    }
} 