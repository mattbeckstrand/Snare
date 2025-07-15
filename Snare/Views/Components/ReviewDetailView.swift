import SwiftUI

/// Twitter-style detailed view of a single review.
struct ReviewDetailView: View {
    let favorite: UserFavorite
    let profile: Profile?
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel

    // Social state
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var showComments = false
    @State private var showShareSheet = false

    // Inline comments & composer
    @State private var comments: [ReviewComment] = []
    @State private var newComment: String = ""
    @State private var replyTarget: ReviewComment? = nil
    @State private var commentToReplyInSheet: ReviewComment?
    @FocusState private var isInputFocused: Bool
    @State private var isLoadingLike = false

    @StateObject private var supabaseService = SupabaseService.shared
    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @StateObject private var reviewService = UnifiedReviewService.shared

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    postContentView
                    Divider().padding(.vertical, 4)
                    repliesSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .safeAreaInset(edge: .bottom) {
                replyComposerView
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
        .onAppear {
            Task {
                await loadComments()
                await loadSocialData()
            }
        }
        .sheet(item: $commentToReplyInSheet) { comment in
            ThreadedReplySheet(
                review: favorite,
                parentComment: comment,
                currentUserProfile: authViewModel.profile,
                onPost: { newReply in
                    Task {
                        await loadComments()
                    }
                }
            )
        }
    }

    // MARK: - Replies Section
    private var repliesSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(comments) { comment in
                IGCommentRowView(
                    comment: comment,
                    onReply: {
                        commentToReplyInSheet = comment
                    },
                    onDelete: { }
                )
                .padding(.vertical, 4)
            }
        }
    }

    // MARK: - Reply Composer
    private var replyComposerView: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 12) {
                if let currentUser = authViewModel.profile {
                    ProfileAvatar(avatarUrl: currentUser.avatar_url, size: 32)
                }
                
                TextField("Post your reply...", text: $newComment, axis: .vertical)
                    .textFieldStyle(PlainTextFieldStyle())
                    .focused($isInputFocused)
                    .lineLimit(1...4)
                
                Button("Post") {
                    Task {
                        await postComment()
                    }
                }
                .disabled(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .foregroundColor(.blue)
                .font(.system(size: 16, weight: .medium))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(.systemBackground))
        }
    }

    @ViewBuilder
    private var postContentView: some View {
        headerRow
        
        if let review = favorite.review, !review.isEmpty {
            Text(review)
                .font(.body)
                .foregroundColor(.primary)
        }

        ratingRow

        artworkView
        
        Text(favorite.createdAt.formatted(date: .abbreviated, time: .shortened))
            .font(.footnote)
            .foregroundColor(.secondary)

        socialBar
    }

    @ViewBuilder
    private var artworkView: some View {
        if favorite.itemType == "song", let song = favorite.toSong() {
            MusicArtworkView(song: song)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .clipped()
                .cornerRadius(12)
        } else if favorite.itemType == "album", let album = favorite.toAlbum() {
            CachedAsyncImage(urlString: album.artworkUrl) { img in
                img.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                Color(.secondarySystemBackground)
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .clipped()
            .cornerRadius(12)
        } else if favorite.itemType == "artist" {
            ArtistArtworkView(artistName: favorite.title ?? favorite.artist ?? "Unknown Artist")
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .clipped()
                .cornerRadius(12)
        }
    }
    
    private var socialBar: some View {
        HStack(spacing: 24) {
            likeButton
            commentButton
            Button(action: { showShareSheet = true }) {
                Image(systemName: "square.and.arrow.up")
            }
        }
        .font(.system(size: 18, weight: .medium))
        .foregroundColor(.primary)
    }

    private var headerRow: some View {
        HStack(alignment: .top, spacing: 8) {
            if let url = profile?.avatar_url {
                ProfileAvatar(avatarUrl: url, size: 40)
            }
            VStack(alignment: .leading) {
                Text(profile?.displayName ?? profile?.username ?? "Unknown")
                    .font(.headline)
                Text("@" + (profile?.username ?? ""))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            Spacer()
        }
    }

    // Moved rating stars display here for immediate context
    @ViewBuilder private var ratingRow: some View {
        if let rating = favorite.rating, rating > 0 {
            HStack(spacing: 2) {
                ForEach(0..<5) { idx in
                    let filled = rating >= Double(idx)+1
                    let half = !filled && rating >= Double(idx)+0.5
                    Image(systemName: filled ? "star.fill" : (half ? "star.leadinghalf.filled" : "star"))
                        .foregroundColor(filled || half ? .yellow : .secondary)
                        .font(.system(size: 10))
                }
                Text(String(format: "%.1f", rating))
                    .foregroundColor(.secondary)
                    .font(.caption)
            }
        }
    }

    // MARK: - Social Buttons
    private var likeButton: some View {
        Button(action: toggleLike) {
            HStack(spacing: 4) {
                if isLoadingLike {
                    ProgressView().scaleEffect(0.6)
                } else {
                    Image(systemName: isLiked ? "heart.fill" : "heart")
                        .foregroundColor(isLiked ? .red : .primary)
                }
                if likeCount > 0 {
                    Text("\(likeCount)").font(.subheadline)
                }
            }
        }
    }

    private var commentButton: some View {
        Button(action: { isInputFocused = true }) {
            HStack(spacing: 4) {
                Image(systemName: "message")
                if commentCount > 0 {
                    Text("\(commentCount)").font(.subheadline)
                }
            }
        }
    }

    // MARK: - Social helpers
    private func loadSocialData() {
        Task { await loadLikeStatus(); await loadLikeCount(); await loadCommentCount() }
    }

    private func loadComments() async {
        do {
            let fetched = try await reviewCommentService.fetchComments(for: favorite.id)
            await MainActor.run { comments = fetched }
        } catch {}
    }
    private func loadLikeStatus() async {
        do { let liked = try await supabaseService.hasLikedReview(favorite.id); await MainActor.run { isLiked = liked } } catch {}
    }
    private func loadLikeCount() async {
        do { let count = try await supabaseService.getLikeCount(for: favorite.id); await MainActor.run { likeCount = count } } catch {}
    }
    private func loadCommentCount() async {
        do { let count = try await reviewCommentService.getCommentCount(for: favorite.id); await MainActor.run { commentCount = count } } catch {}
    }

    private func toggleLike() {
        guard !isLoadingLike else { return }
        isLoadingLike = true
        let prev = isLiked
        isLiked.toggle()
        likeCount += isLiked ? 1 : -1
        Task {
            do {
                if prev {
                    try await supabaseService.unlikeReview(favorite.id)
                } else {
                    try await supabaseService.likeReview(favorite.id)
                }
                await loadLikeCount()
                await MainActor.run { isLoadingLike = false }
            } catch {
                await MainActor.run {
                    isLiked = prev
                    likeCount += prev ? 1 : -1
                    isLoadingLike = false
                }
            }
        }
    }

    // MARK: - Composer
    private func postComment() async {
        let content = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        let parentId = replyTarget?.id
        newComment = ""
        replyTarget = nil
        Task {
            do {
                let comment = try await reviewCommentService.addComment(reviewId: favorite.id, content: content, parentId: parentId)
                await loadComments()
                await loadCommentCount()
            } catch {}
        }
    }
} 
