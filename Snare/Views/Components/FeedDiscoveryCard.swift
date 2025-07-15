import SwiftUI

/// Card for discovery shares in feed – emphasises artwork with a discovery pill and user overlay.
struct FeedDiscoveryCard: View {
    let discovery: Discovery
    let profile: Profile?
    var onUserTapped: (() -> Void)? = nil
    var onCardTapped: (() -> Void)? = nil
    var onAlbumArtTapped: (() -> Void)? = nil

    // MARK: - Helpers
    private var song: Song? { discovery.toSong() }
    private var username: String { profile?.displayName ?? profile?.username ?? "Unknown" }
    private var avatarUrl: String? { profile?.avatar_url }
    private var title: String { song?.title ?? discovery.title ?? "Unknown" }
    private var artist: String { song?.artist ?? discovery.artist ?? "" }

    // MARK: - Body
    var body: some View {
        Button(action: { onCardTapped?() }) {
            VStack(alignment: .leading, spacing: 8) {
                // Artwork (uses shared MusicArtworkView for consistent loading)
                ZStack(alignment: .topLeading) {
                    if let song = song {
                        MusicArtworkView(song: song)
                            .aspectRatio(1, contentMode: .fill)
                    } else {
                        Color(.secondarySystemBackground)
                            .aspectRatio(1, contentMode: .fill)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(discoveryPill, alignment: .topLeading)
                .onTapGesture {
                    onAlbumArtTapped?()
                }

                // Username, song title, and artist
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        // Smaller avatar (24x24) for compact header
                        ProfileAvatar(avatarUrl: avatarUrl, size: 24)

                        Text(username)
                            .font(.system(size: 14, weight: .semibold))
                            .lineLimit(1)
                    }

                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    if !artist.isEmpty {
                        Text(artist)
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 4)

                // Social bar (likes / comments / share) – simplified for discoveries
                HStack(spacing: 20) {
                    Button(action: toggleLike) {
                        HStack(spacing: 3) {
                            Image(systemName: isLiked ? "heart.fill" : "heart")
                                .foregroundColor(isLiked ? .red : .secondary)
                                .font(.system(size: 14))
                            if likeCount > 0 {
                                Text("\(likeCount)").font(.system(size: 12))
                            }
                        }
                    }
                    .buttonStyle(PlainButtonStyle())

                    Button(action: { onCardTapped?() }) {
                        HStack(spacing: 3) {
                            Image(systemName: "message")
                                .font(.system(size: 14))
                            if commentCount > 0 {
                                Text("\(commentCount)").font(.system(size: 12))
                            }
                        }
                    }
                    .buttonStyle(PlainButtonStyle())

                    Button(action: { onCardTapped?() }) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 14))
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .foregroundColor(.secondary)
                .padding(.horizontal, 4)
            }
            .padding(12)
            .background(Color(.systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Color.black.opacity(0.08), radius: 6, x: 0, y: 4)
        }
        .buttonStyle(PlainButtonStyle())
        .onAppear {
            loadSocialData()
        }
    }

    // MARK: - Subviews
    private var discoveryPill: some View {
        Text("DISCOVERY")
            .font(.caption2.bold())
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                LinearGradient(
                    colors: [Color.purple, Color.indigo],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .clipShape(Capsule())
            .padding(6)
    }

    // MARK: - Social State
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0

    @StateObject private var supabaseService = SupabaseService.shared
    @StateObject private var reviewCommentService = ReviewCommentService.shared

    private func toggleLike() {
        // Simple optimistic toggle – backend integration TBD
        isLiked.toggle()
        likeCount += isLiked ? 1 : -1
    }

    private func loadSocialData() {
        Task {
            await loadCommentCount()
            // TODO: Add like count loading for discoveries when backend supports it
        }
    }

    private func loadCommentCount() async {
        // For now, discoveries don't have comments in the backend
        // This is a placeholder for future implementation
        await MainActor.run { commentCount = 0 }
    }
} 