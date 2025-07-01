import SwiftUI

struct OtherUserReviewsView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedTab: ReviewTab = .songs
    
    enum ReviewTab: String, CaseIterable {
        case songs, albums, artists
        
        var icon: String {
            switch self {
            case .songs: return "music.note"
            case .albums: return "square.stack"
            case .artists: return "person.2.fill"
            }
        }
        
        var label: String {
            switch self {
            case .songs: return "Songs"
            case .albums: return "Albums"
            case .artists: return "Artists"
            }
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Reviews header
            HStack {
                Text("Reviews")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
            
            // Tab navigation
            HStack(spacing: 16) {
                ForEach(ReviewTab.allCases, id: \.self) { tab in
                    Button(action: { 
                        withAnimation(.easeInOut(duration: 0.25)) {
                            selectedTab = tab
                        }
                    }) {
                        VStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(selectedTab == tab ? Color.black : Color.gray.opacity(0.1))
                                    .frame(width: 60, height: 60)
                                
                                Image(systemName: tab.icon)
                                    .font(.system(size: 24, weight: .medium))
                                    .foregroundColor(selectedTab == tab ? .white : .gray)
                            }
                            
                            Text(tab.label)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundColor(selectedTab == tab ? .black : .gray)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            
            // Content based on selection
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch selectedTab {
                    case .songs:
                        ReviewSongsList(favorites: viewModel.favoriteSongs)
                    case .albums:
                        ReviewAlbumsList(favorites: viewModel.favoriteAlbums)
                    case .artists:
                        ReviewArtistsList(favorites: viewModel.favoriteArtists)
                    }
                }
                .padding(.horizontal, 24)
            }
        }
    }
}

// MARK: - Review Lists

struct ReviewSongsList: View {
    let favorites: [UserFavorite]
    
    var body: some View {
        LazyVStack(spacing: 12) {
            ForEach(favorites.filter { $0.review != nil || $0.rating != nil }, id: \.id) { favorite in
                ReviewItemCard(favorite: favorite, itemType: .song)
            }
            
            if favorites.filter({ $0.review != nil || $0.rating != nil }).isEmpty {
                EmptyReviewsView(itemType: "songs")
            }
        }
    }
}

struct ReviewAlbumsList: View {
    let favorites: [UserFavorite]
    
    var body: some View {
        LazyVStack(spacing: 12) {
            ForEach(favorites.filter { $0.review != nil || $0.rating != nil }, id: \.id) { favorite in
                ReviewItemCard(favorite: favorite, itemType: .album)
            }
            
            if favorites.filter({ $0.review != nil || $0.rating != nil }).isEmpty {
                EmptyReviewsView(itemType: "albums")
            }
        }
    }
}

struct ReviewArtistsList: View {
    let favorites: [UserFavorite]
    
    var body: some View {
        LazyVStack(spacing: 12) {
            ForEach(favorites.filter { $0.review != nil || $0.rating != nil }, id: \.id) { favorite in
                ReviewItemCard(favorite: favorite, itemType: .artist)
            }
            
            if favorites.filter({ $0.review != nil || $0.rating != nil }).isEmpty {
                EmptyReviewsView(itemType: "artists")
            }
        }
    }
}

// MARK: - Review Item Card

struct ReviewItemCard: View {
    let favorite: UserFavorite
    let itemType: ReviewItemType
    @State private var comments: [ReviewComment] = []
    @State private var newComment: String = ""
    @State private var isLoadingComments = false
    @State private var showComments = false
    @State private var showDetailView = false
    @EnvironmentObject var authViewModel: AuthViewModel
    
    enum ReviewItemType {
        case song, album, artist
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Make the main content clickable
            Button(action: {
                showDetailView = true
            }) {
                VStack(alignment: .leading, spacing: 12) {
                    // Item info and rating
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            if let title = favorite.title {
                                Text(title)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.primary)
                            }
                            if let artist = favorite.artist {
                                Text(artist)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                        }
                        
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
                    
                    // Review text
                    if let review = favorite.review, !review.isEmpty {
                        Text(review)
                            .font(.system(size: 14))
                            .foregroundColor(.primary)
                            .padding(12)
                            .background(Color.gray.opacity(0.1))
                            .cornerRadius(8)
                            .lineLimit(3) // Limit lines to encourage clicking for full view
                    }
                }
            }
            .buttonStyle(PlainButtonStyle())
            
            // Comments section (not clickable)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showComments.toggle()
                        }
                        if showComments && comments.isEmpty {
                            loadComments()
                        }
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "bubble.left")
                                .font(.system(size: 12))
                            Text("\(comments.count) Comments")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundColor(.blue)
                    }
                    
                    Spacer()
                    
                    Text(favorite.createdAt.formatted(.relative(presentation: .named)))
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                }
                
                if showComments {
                    Divider()
                    
                    // Comments list
                    if isLoadingComments {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    } else {
                        ForEach(comments) { comment in
                            CommentRowView(comment: comment)
                        }
                    }
                    
                    // Add comment
                    HStack {
                        TextField("Add a comment...", text: $newComment)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .font(.system(size: 14))
                        
                        Button("Post") {
                            Task {
                                await postComment()
                            }
                        }
                        .disabled(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .font(.system(size: 14, weight: .medium))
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
        .sheet(isPresented: $showDetailView) {
            NavigationView {
                destinationView()
                    .environmentObject(authViewModel)
            }
        }
    }
    
    @ViewBuilder
    private func destinationView() -> some View {
        switch itemType {
        case .song:
            if let song = favorite.toSong() {
                OtherUserSongDetailView(
                    song: song,
                    userFavorite: favorite,
                    onDone: {
                        showDetailView = false
                    }
                )
            } else {
                Text("Unable to load song details")
                    .navigationTitle("Error")
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Done") {
                                showDetailView = false
                            }
                        }
                    }
            }
        case .album:
            if let album = favorite.toAlbum() {
                OtherUserAlbumDetailView(
                    album: album,
                    userFavorite: favorite,
                    onDone: {
                        showDetailView = false
                    }
                )
            } else {
                Text("Unable to load album details")
                    .navigationTitle("Error")
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Done") {
                                showDetailView = false
                            }
                        }
                    }
            }
        case .artist:
            if let artistName = favorite.artist {
                OtherUserArtistDetailView(
                    artist: artistName,
                    userFavorite: favorite,
                    onDone: {
                        showDetailView = false
                    }
                )
            } else {
                Text("Unable to load artist details")
                    .navigationTitle("Error")
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Done") {
                                showDetailView = false
                            }
                        }
                    }
            }
        }
    }
    
    private func loadComments() {
        Task {
            isLoadingComments = true
            do {
                comments = try await ReviewCommentService.shared.fetchComments(for: favorite.id)
            } catch {
                print("Error loading comments: \(error)")
            }
            isLoadingComments = false
        }
    }
    
    private func postComment() async {
        let commentText = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !commentText.isEmpty else { return }
        
        do {
            let newCommentObj = try await ReviewCommentService.shared.addComment(
                reviewId: favorite.id,
                content: commentText
            )
            comments.append(newCommentObj)
            newComment = ""
        } catch {
            print("Error posting comment: \(error)")
        }
    }
}

// MARK: - Comment Row View

struct CommentRowView: View {
    let comment: ReviewComment
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showDeleteAlert = false
    
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ProfileAvatar.small(avatarUrl: comment.author?.avatarURL)
            
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(comment.author?.username ?? "Unknown")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    Spacer()
                    
                    Text(comment.createdAt.formatted(.relative(presentation: .named)))
                        .font(.system(size: 10))
                        .foregroundColor(.gray)
                    
                    if comment.authorId.uuidString == authViewModel.user?.id {
                        Button(action: {
                            showDeleteAlert = true
                        }) {
                            Image(systemName: "trash")
                                .font(.system(size: 10))
                                .foregroundColor(.red)
                        }
                    }
                }
                
                Text(comment.content)
                    .font(.system(size: 12))
                    .foregroundColor(.primary)
            }
        }
        .padding(.vertical, 4)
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
            // Note: In a real implementation, you'd want to update the parent's comments array
        } catch {
            print("Error deleting comment: \(error)")
        }
    }
}

// MARK: - Empty Reviews View

struct EmptyReviewsView: View {
    let itemType: String
    
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "text.bubble")
                .font(.system(size: 40))
                .foregroundColor(.gray.opacity(0.5))
            
            Text("No \(itemType) reviews yet")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.gray)
            
            Text("This user hasn't reviewed any \(itemType) yet.")
                .font(.system(size: 14))
                .foregroundColor(.gray.opacity(0.7))
                .multilineTextAlignment(.center)
        }
        .padding(40)
        .frame(maxWidth: .infinity)
    }
} 