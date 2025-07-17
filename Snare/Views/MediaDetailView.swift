import SwiftUI

// MARK: - Unified Media Detail View
// Single view for displaying Song, Album, and Artist details with unified review functionality

struct MediaDetailView: View {
    // MARK: - Media Types
    enum MediaType: Identifiable, Hashable {
        case song(Song)
        case album(Album)
        case artist(String)
        
        // Identifiable conformance
        var id: String {
            switch self {
            case .song(let song): return song.id.uuidString
            case .album(let album): return album.id.uuidString
            case .artist(let name): return name
            }
        }
        
        // Hashable conformance
        func hash(into hasher: inout Hasher) {
            hasher.combine(id)
        }
        
        // Equatable via id
        static func == (lhs: MediaType, rhs: MediaType) -> Bool {
            lhs.id == rhs.id
        }
        
        var title: String {
            switch self {
            case .song(let song): return song.title
            case .album(let album): return album.title
            case .artist(let artist): return artist
            }
        }
        
        var subtitle: String? {
            switch self {
            case .song(let song): return song.artist
            case .album(let album): return album.artist
            case .artist: return nil
            }
        }
        
        var tertiary: String? {
            switch self {
            case .song(let song): return song.album
            case .album, .artist: return nil
            }
        }
        
        var artworkUrl: String? {
            switch self {
            case .song(let song): return song.albumArtUrl
            case .album(let album): return album.artworkUrl
            case .artist: return nil
            }
        }
        
        var iconName: String {
            switch self {
            case .song: return "music.note"
            case .album: return "opticaldisc"
            case .artist: return "person.2.fill"
            }
        }
    }
    
    // MARK: - Properties
    let mediaType: MediaType
    let isOwner: Bool
    let userFavorite: UserFavorite? // For other users' reviews
    var onDelete: () -> Void
    var onDone: (() -> Void)? = nil
    var onUpdate: (() -> Void)? = nil
    var onShare: (() -> Void)? = nil
    
    @State private var showDeleteAlert = false
    @State private var showReviewModal = false
    @State private var showShareSheet = false
    @State private var myReview: String? = nil
    @State private var myRating: Double? = nil
    @State private var isFavorite = false
    @State private var comments: [ReviewComment] = []
    @State private var newComment: String = ""
    @State private var isLoadingComments = false

    @ObservedObject private var profileViewModel = ProfileViewModel.shared
    @EnvironmentObject var authViewModel: AuthViewModel
    
    // MARK: - Body
    var body: some View {
        VStack(spacing: 16) {
            // Media artwork
            artworkSection
            
            // Media info
            mediaInfoSection
            
            // Review section (different for owner vs other user)
            if isOwner {
                // Owner: Add/Edit Review Button
                addReviewButton
                
                // Your review section (if exists)
                if hasExistingReview {
                    reviewSection
                }
            } else if let favorite = userFavorite {
                // Other user: Display their review
                otherUserReviewSection(favorite: favorite)
            }
            
            // Comments section (for other users' reviews)
            if !isOwner && userFavorite != nil {
                commentsSection
            }
            
            // Share button (if provided)
            if onShare != nil {
                shareButton
            }
            
            Spacer()
        }
        .padding(.top)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if isOwner {
                    Menu {
                        Button(role: .destructive) {
                            showDeleteAlert = true
                        } label: {
                            Label("Delete Favorite", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title2)
                    }
                } else {
                    Button("Done") {
                        onDone?()
                    }
                    .font(.headline)
                }
            }
        }
        .alert(isPresented: $showDeleteAlert) {
            Alert(
                title: Text("Delete Favorite"),
                message: Text("Are you sure you want to remove this \(mediaTypeName) from your favorites?"),
                primaryButton: .destructive(Text("Delete"), action: onDelete),
                secondaryButton: .cancel()
            )
        }
        .sheet(isPresented: $showReviewModal) {
            UnifiedReviewView.create(
                for: mediaType,
                isPresented: $showReviewModal,
                onSuccess: {
                    Task {
                        await ProfileViewModel.shared.fetchFavorites()
                        loadReviewData()
                        onUpdate?()
                    }
                }
            )
        }
        .onAppear {
            loadReviewData()
            if !isOwner && userFavorite != nil {
                loadComments()
            }
        }
    }
    
    // MARK: - Computed Properties
    private var hasExistingReview: Bool {
        return myReview != nil && !myReview!.isEmpty || (myRating != nil && myRating! > 0)
    }
    
    private var mediaTypeName: String {
        switch mediaType {
        case .song: return "song"
        case .album: return "album"
        case .artist: return "artist"
        }
    }
    
    // MARK: - View Components
    private var artworkSection: some View {
        Group {
            if let artworkUrl = mediaType.artworkUrl, !artworkUrl.isEmpty {
                CachedAsyncImage(urlString: artworkUrl) { image in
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
                        Image(systemName: mediaType.iconName)
                            .appTextStyle(.display)
                            .appForeground(AppColors.secondary)
                    )
            }
        }
    }
    
    private var mediaInfoSection: some View {
        VStack(spacing: 6) {
            Text(mediaType.title)
                .appTextStyle(.title)
                .fontWeight(.bold)
                .multilineTextAlignment(.center)
            
            if let subtitle = mediaType.subtitle {
                Text(subtitle)
                    .appTextStyle(.headline)
                    .appForeground(AppColors.secondary)
                    .multilineTextAlignment(.center)
            }
            
            if let tertiary = mediaType.tertiary {
                Text(tertiary)
                    .appTextStyle(.secondary)
                    .appForeground(AppColors.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 20)
    }
    
    private var addReviewButton: some View {
        Button(action: { showReviewModal = true }) {
            HStack {
                Image(systemName: "star.fill")
                Text(hasExistingReview ? "Edit Review" : "Add Review")
                    .appTextStyle(.body)
                    .fontWeight(.semibold)
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color.accentColor)
            .cornerRadius(14)
        }
        .padding(.horizontal, 24)
    }
    
    private var reviewSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Your Review")
                    .appTextStyle(.secondary)
                Spacer()
                Button("Edit") { showReviewModal = true }
                    .appTextStyle(.secondary)
            }
            if let rating = myRating, rating > 0 {
                HStack(spacing: 2) {
                    ForEach(0..<5, id: \.self) { idx in
                        // Determine full, half, or empty star
                        let lower = Double(idx)
                        let symbol: String = {
                            if rating >= lower + 1.0 {
                                return "star.fill"
                            } else if rating >= lower + 0.5 {
                                return "star.leadinghalf.filled"
                            } else {
                                return "star"
                            }
                        }()
                        Image(systemName: symbol)
                            .foregroundColor(symbol == "star" ? .gray : .yellow)
                    }
                }
            }
            if let text = myReview, !text.isEmpty {
                Text(text)
                    .appTextStyle(.secondary)
                    .foregroundColor(.primary)
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
        .padding(.horizontal, 24)
    }
    
    private func otherUserReviewSection(favorite: UserFavorite) -> some View {
        VStack(spacing: 8) {
            Text("\(favorite.user?.username ?? "User")'s Rating")
                .appTextStyle(.headline)
            
            if let rating = favorite.rating, rating > 0 {
                HStack(spacing: 2) {
                    ForEach(0..<5, id: \.self) { index in
                        let symbol: String = {
                            let lower = Double(index)
                            if rating >= lower + 1.0 {
                                return "star.fill"
                            } else if rating >= lower + 0.5 {
                                return "star.leadinghalf.filled"
                            } else {
                                return "star"
                            }
                        }()
                        Image(systemName: symbol)
                            .appTextStyle(.title)
                            .foregroundColor(symbol == "star" ? .gray : .yellow)
                    }
                }
            }
            
            if let review = favorite.review, !review.isEmpty {
                Divider()
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(favorite.user?.username ?? "User")'s Review")
                        .appTextStyle(.headline)
                    
                    Text(review)
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                }
                .padding(.horizontal)
            }
        }
    }
    
    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Comments")
                .appTextStyle(.headline)
                .padding(.horizontal, 24)
            
            if isLoadingComments {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding()
            } else if comments.isEmpty {
                Text("No comments yet")
                    .appTextStyle(.secondary)
                    .appForeground(AppColors.secondary)
                    .frame(maxWidth: .infinity)
                    .padding()
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(comments) { comment in
                        CommentRow(comment: comment)
                    }
                }
                .padding(.horizontal, 24)
            }
            
            // Add comment section
            HStack(spacing: 12) {
                TextField("Add a comment...", text: $newComment)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                
                Button("Post") {
                    addComment()
                }
                .disabled(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .appTextStyle(.secondary)
                .foregroundColor(.blue)
            }
            .padding(.horizontal, 24)
        }
    }
    
    private var shareButton: some View {
        Button(action: { onShare?() }) {
            HStack {
                Image(systemName: "square.and.arrow.up")
                    .appTextStyle(.body)
                Text("Share")
                    .appTextStyle(.body)
            }
            .foregroundColor(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Color.blue)
            .cornerRadius(25)
        }
        .padding(.top, 8)
    }
    
    // MARK: - Data Loading
    private func loadReviewData() {
        Task {
            // Check if media is already a favorite
            let isAlreadyFavorite = await checkIfFavorite()
            
            // Load both review and rating concurrently
            async let reviewTask = UnifiedReviewService.shared.getReview(for: mediaType)
            async let ratingTask = UnifiedReviewService.shared.getRating(for: mediaType)
            
            let savedReview = await reviewTask
            let savedRating = await ratingTask
            
            await MainActor.run {
                isFavorite = isAlreadyFavorite
                myReview = savedReview
                myRating = savedRating
            }
        }
    }
    
    private func checkIfFavorite() async -> Bool {
        switch mediaType {
        case .song(let song):
            return profileViewModel.favoriteSongs.contains { $0.id == song.id }
        case .album(let album):
            return profileViewModel.favoriteAlbums.contains { $0.id == album.id }
        case .artist(let artist):
            return profileViewModel.favoriteArtists.contains { $0 == artist }
        }
    }
    
    private func loadComments() {
        guard let reviewId = userFavorite?.id else { return }
        
        Task {
            isLoadingComments = true
            do {
                let loadedComments = try await ReviewCommentService.shared.fetchComments(for: reviewId)
                await MainActor.run {
                    comments = loadedComments
                    isLoadingComments = false
                }
            } catch {
                await MainActor.run {
                    isLoadingComments = false
                }
            }
        }
    }
    
    private func addComment() {
        guard let reviewId = userFavorite?.id,
              !newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        
        let commentText = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        newComment = ""
        
        Task {
            do {
                let newCommentObj = try await ReviewCommentService.shared.addComment(
                    reviewId: reviewId,
                    content: commentText
                )
                await MainActor.run {
                    comments.append(newCommentObj)
                }
            } catch {
            }
        }
    }
}

// MARK: - Comment Row
struct CommentRow: View {
    let comment: ReviewComment
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showDeleteAlert = false
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ProfileAvatar.small(avatarUrl: comment.author?.avatar_url)
            
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(comment.author?.display_name ?? comment.author?.username ?? "Unknown")
                        .appTextStyle(.secondary)
                    
                    Text(comment.createdAt, style: .time)
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    if isCurrentUserComment {
                        Button("Delete") {
                            showDeleteAlert = true
                        }
                        .appTextStyle(.caption)
                        .foregroundColor(.red)
                    }
                }
                
                Text(comment.content)
                    .appTextStyle(.secondary)
                    .foregroundColor(.primary)
            }
        }
        .alert("Delete Comment", isPresented: $showDeleteAlert) {
            Button("Delete", role: .destructive) {
                deleteComment()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Are you sure you want to delete this comment?")
        }
    }
    
    private var isCurrentUserComment: Bool {
        // Compare UUID to String by converting UUID to String
        guard let currentUserId = authViewModel.user?.id else { return false }
        return comment.authorId.uuidString == currentUserId
    }
    
    private func deleteComment() {
        Task {
            do {
                try await ReviewCommentService.shared.deleteComment(commentId: comment.id)
                // Note: The parent view should handle removing the comment from the list
            } catch {
            }
        }
    }
}

// MARK: - UnifiedReviewView Extension for MediaType
extension UnifiedReviewView {
    static func create(
        for mediaType: MediaDetailView.MediaType,
        isPresented: Binding<Bool>,
        onSuccess: (() -> Void)? = nil
    ) -> UnifiedReviewView {
        switch mediaType {
        case .song(let song):
            return UnifiedReviewView.create(
                for: song,
                isPresented: isPresented,
                onSuccess: onSuccess
            )
        case .album(let album):
            return UnifiedReviewView.create(
                for: album,
                isPresented: isPresented,
                onSuccess: onSuccess
            )
        case .artist(let artist):
            return UnifiedReviewView.create(
                for: artist,
                isPresented: isPresented,
                onSuccess: onSuccess
            )
        }
    }
}

// MARK: - UnifiedReviewService Extension for MediaType
extension UnifiedReviewService {
    func getReview(for mediaType: MediaDetailView.MediaType) async -> String? {
        switch mediaType {
        case .song(let song):
            return await getReview(for: song)
        case .album(let album):
            return await getReview(for: album)
        case .artist(let artist):
            return await getReview(for: artist)
        }
    }
    
    func getRating(for mediaType: MediaDetailView.MediaType) async -> Double? {
        switch mediaType {
        case .song(let song):
            return await getRating(for: song)
        case .album(let album):
            return await getRating(for: album)
        case .artist(let artist):
            return await getRating(for: artist)
        }
    }
} 
