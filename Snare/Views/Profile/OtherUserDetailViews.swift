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
        VStack(spacing: 16) {
            if !song.albumArtUrl.isEmpty {
                CachedAsyncImage(urlString: song.albumArtUrl) { image in
                    image.resizable().aspectRatio(contentMode: .fit)
                } placeholder: {
                    Color(.systemGray5)
                }
                .frame(width: 180, height: 180)
                .cornerRadius(16)
            } else {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.systemGray5))
                    .frame(width: 180, height: 180)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 60))
                            .foregroundColor(.gray)
                    )
            }
            
            Text(song.title)
                .font(.title2).fontWeight(.bold)
                .multilineTextAlignment(.center)
            Text(song.artist)
                .font(.headline).foregroundColor(.secondary)
            Text(song.album)
                .font(.subheadline).foregroundColor(.gray)
            
            // User's review section
            if let favorite = userFavorite {
                VStack(spacing: 8) {
                    Text("\(favorite.user?.username ?? "User")'s Rating")
                        .font(.headline)
                    
                    if let rating = favorite.rating, rating > 0 {
                        HStack(spacing: 2) {
                            ForEach(0..<5) { index in
                                Image(systemName: index < rating ? "star.fill" : "star")
                                    .font(.system(size: 24))
                                    .foregroundColor(index < rating ? .yellow : .gray.opacity(0.3))
                            }
                        }
                    }
                }
                
                Divider()
                
                if let review = favorite.review, !review.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(favorite.user?.username ?? "User")'s Note")
                            .font(.headline)
                        
                        Text(review)
                            .font(.system(size: 15))
                            .foregroundColor(.primary)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                    }
                    .padding(.horizontal)
                }
            }
            
            // Instagram-style Comments section
            InstagramCommentsSection(
                reviewId: userFavorite?.id ?? "",
                comments: $comments,
                newComment: $newComment,
                isLoadingComments: $isLoadingComments
            )
            .environmentObject(authViewModel)
            
            Spacer()
        }
        .padding(.top)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Done") {
                    onDone()
                }
                .font(.headline)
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
        VStack(spacing: 16) {
            if !album.artworkUrl.isEmpty {
                CachedAsyncImage(urlString: album.artworkUrl) { image in
                    image.resizable().aspectRatio(contentMode: .fit)
                } placeholder: {
                    Color(.systemGray5)
                }
                .frame(width: 180, height: 180)
                .cornerRadius(16)
            } else {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.systemGray5))
                    .frame(width: 180, height: 180)
                    .overlay(
                        Image(systemName: "square.stack")
                            .font(.system(size: 60))
                            .foregroundColor(.gray)
                    )
            }
            
            Text(album.title)
                .font(.title2).fontWeight(.bold)
                .multilineTextAlignment(.center)
            Text(album.artist)
                .font(.headline).foregroundColor(.secondary)
            
            if let releaseDate = album.releaseDate {
                Text("\(Calendar.current.component(.year, from: releaseDate))")
                    .font(.subheadline).foregroundColor(.gray)
            }
            
            // User's review section
            if let favorite = userFavorite {
                VStack(spacing: 8) {
                    Text("\(favorite.user?.username ?? "User")'s Rating")
                        .font(.headline)
                    
                    if let rating = favorite.rating, rating > 0 {
                        HStack(spacing: 2) {
                            ForEach(0..<5) { index in
                                Image(systemName: index < rating ? "star.fill" : "star")
                                    .font(.system(size: 24))
                                    .foregroundColor(index < rating ? .yellow : .gray.opacity(0.3))
                            }
                        }
                    }
                }
                
                Divider()
                
                if let review = favorite.review, !review.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(favorite.user?.username ?? "User")'s Review")
                            .font(.headline)
                        
                        Text(review)
                            .font(.system(size: 15))
                            .foregroundColor(.primary)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                    }
                    .padding(.horizontal)
                }
            }
            
            // Instagram-style Comments section
            InstagramCommentsSection(
                reviewId: userFavorite?.id ?? "",
                comments: $comments,
                newComment: $newComment,
                isLoadingComments: $isLoadingComments
            )
            .environmentObject(authViewModel)
            
            Spacer()
        }
        .padding(.top)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Done") {
                    onDone()
                }
                .font(.headline)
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
        VStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemGray5))
                .frame(width: 180, height: 180)
                .overlay(
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.gray)
                )
            
            Text(artist)
                .font(.title2).fontWeight(.bold)
                .multilineTextAlignment(.center)
            
            // User's review section
            if let favorite = userFavorite {
                VStack(spacing: 8) {
                    Text("\(favorite.user?.username ?? "User")'s Rating")
                        .font(.headline)
                    
                    if let rating = favorite.rating, rating > 0 {
                        HStack(spacing: 2) {
                            ForEach(0..<5) { index in
                                Image(systemName: index < rating ? "star.fill" : "star")
                                    .font(.system(size: 24))
                                    .foregroundColor(index < rating ? .yellow : .gray.opacity(0.3))
                            }
                        }
                    }
                }
                
                Divider()
                
                if let review = favorite.review, !review.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(favorite.user?.username ?? "User")'s Note")
                            .font(.headline)
                        
                        Text(review)
                            .font(.system(size: 15))
                            .foregroundColor(.primary)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                    }
                    .padding(.horizontal)
                }
            }
            
            // Instagram-style Comments section
            InstagramCommentsSection(
                reviewId: userFavorite?.id ?? "",
                comments: $comments,
                newComment: $newComment,
                isLoadingComments: $isLoadingComments
            )
            .environmentObject(authViewModel)
            
            Spacer()
        }
        .padding(.top)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Done") {
                    onDone()
                }
                .font(.headline)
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

// MARK: - Instagram-style Comments Section

struct InstagramCommentsSection: View {
    let reviewId: String
    @Binding var comments: [ReviewComment]
    @Binding var newComment: String
    @Binding var isLoadingComments: Bool
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Comments header
            HStack {
                Text("Comments")
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                Text("\(comments.count)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.gray)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            
            Divider()
            
            // Comments list
            if isLoadingComments {
                HStack {
                    Spacer()
                    ProgressView()
                        .padding(.vertical, 20)
                    Spacer()
                }
            } else if comments.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "bubble.left")
                        .font(.system(size: 20))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No comments yet")
                        .font(.system(size: 14))
                        .foregroundColor(.gray)
                    Text("Be the first to comment!")
                        .font(.system(size: 12))
                        .foregroundColor(.gray.opacity(0.7))
                }
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(comments) { comment in
                        InstagramCommentRow(comment: comment) {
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
                VStack(spacing: 0) {
                    Divider()
                    
                    HStack(spacing: 12) {
                        // User's avatar
                        ProfileAvatar.small(avatarUrl: authViewModel.user?.avatarURL)
                        
                        // Comment input
                        HStack {
                            TextField("Add a comment...", text: $newComment, axis: .vertical)
                                .font(.system(size: 14))
                                .lineLimit(1...4)
                            
                            if !newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Button("Post") {
                                    Task {
                                        await postComment()
                                    }
                                }
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.blue)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(.systemGray6))
                        .cornerRadius(20)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
        }
        .background(Color(.systemBackground))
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

struct InstagramCommentRow: View {
    let comment: ReviewComment
    let onDelete: () -> Void
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showDeleteAlert = false
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                // User avatar
                ProfileAvatar.small(avatarUrl: comment.author?.avatarURL)
                
                // Comment content
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            // Username and comment text in one line
                            Text(attributedCommentText)
                                .font(.system(size: 14))
                                .fixedSize(horizontal: false, vertical: true)
                            
                            // Time and actions
                            HStack(spacing: 16) {
                                Text(comment.createdAt.formatted(.relative(presentation: .named)))
                                    .font(.system(size: 12))
                                    .foregroundColor(.gray)
                                
                                // Only show delete for own comments
                                if comment.authorId.uuidString == authViewModel.user?.id {
                                    Button("Delete") {
                                        showDeleteAlert = true
                                    }
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.gray)
                                }
                            }
                        }
                        
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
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
    
    private var attributedCommentText: AttributedString {
        var attributedString = AttributedString()
        
        // Username in bold
        var usernameText = AttributedString(comment.author?.username ?? "Unknown")
        usernameText.font = .system(size: 14, weight: .semibold)
        usernameText.foregroundColor = .primary
        
        // Space
        let spaceText = AttributedString(" ")
        
        // Comment content in regular weight
        var commentText = AttributedString(comment.content)
        commentText.font = .system(size: 14)
        commentText.foregroundColor = .primary
        
        attributedString.append(usernameText)
        attributedString.append(spaceText)
        attributedString.append(commentText)
        
        return attributedString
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

// MARK: - Legacy Components (kept for compatibility)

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