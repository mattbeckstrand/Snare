import SwiftUI

/// Twitter-style detailed view of a single review.
struct ReviewDetailView: View {
    let favorite: UserFavorite
    let profile: Profile?
    @Environment(\.dismiss) private var dismiss

    // Social state
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var showComments = false
    @State private var showShareSheet = false
    @State private var isLoadingLike = false

    @StateObject private var supabaseService = SupabaseService.shared
    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @StateObject private var reviewService = UnifiedReviewService.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                headerRow
                // Review text (comment)
                if let review = favorite.review, !review.isEmpty {
                    Text(review)
                        .font(.body)
                        .foregroundColor(.primary)
                }

                // Stars under comment
                ratingRow

                // Artwork after stars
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
                // Timestamp & stats placeholder
                Text(favorite.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.footnote)
                    .foregroundColor(.secondary)

                // Social bar
                HStack(spacing: 24) {
                    likeButton
                    commentButton
                    Button(action: { showShareSheet = true }) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.primary)

                // Replies label
                Divider().padding(.vertical, 4)
                Text("Replies")
                    .font(.headline)
                    .foregroundColor(.primary)
            }
            .padding()
        }
        .navigationTitle("Post")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(action: { dismiss() }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .medium))
                }
            }
        }
        .onAppear(perform: loadSocialData)
        .sheet(isPresented: $showComments) {
            ReviewCommentsSheet(review: favorite, commentCount: $commentCount, onDismiss: { showComments = false })
        }
        .sheet(isPresented: $showShareSheet) {
            ReviewShareSheet(review: favorite, onDismiss: { showShareSheet = false })
        }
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
        Button(action: { showComments = true }) {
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
} 