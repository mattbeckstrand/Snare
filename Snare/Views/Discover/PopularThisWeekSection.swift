import SwiftUI

struct PopularThisWeekSection: View {
    @ObservedObject var viewModel: DiscoverViewModel = DiscoverViewModel.shared
    @State private var selectedProfileId: String? = nil
    @State private var selectedReviewItem: FeedItem? = nil
    
    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            // Most Listened Today Section
            mostListenedSection
            
            // Most Reviews Today Section
            mostReviewedSection
            
            // Review Spotlights
            mostLikedReviewSection
        }
        .fullScreenCover(item: $selectedReviewItem) { item in
            if case .review(let review, _) = item {
                let startingItem: SimpleReviewFeed.StartingItem? = {
                    switch review.itemType {
                    case "song":
                        if let song = review.toSong() { return .song(song) }
                    case "album":
                        if let album = review.toAlbum() { return .album(album) }
                    case "artist":
                        if let artistName = review.title { return .artist(artistName) }
                    default: break
                    }
                    return nil
                }()
                SimpleReviewFeed(
                    filter: .all,
                    title: "Reviews",
                    onReviewTapped: { _, _ in },
                    onUserTapped: { profile in
                        selectedReviewItem = nil
                        selectedProfileId = profile.id
                    },
                    startingItem: startingItem
                )
            } else {
                EmptyView()
            }
        }
        .sheet(item: $selectedProfileId) { userId in
            if let uuid = UUID(uuidString: userId) {
                                            ProfileNavigationHelper.profileView(for: uuid)
            }
        }
    }
    
    // MARK: - Most Listened This Week
    private var mostListenedSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Most Listened This Week")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
                
                Button("See All") {
                    // TODO: Navigate to full list
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.blue)
            }
            .padding(.horizontal, 16)
            
            if viewModel.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else if viewModel.mostListenedToday.isEmpty {
                Text("No songs played this week yet")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.gray)
                    .padding(.horizontal, 20)
            } else {
                horizontalSongScroll(songs: viewModel.mostListenedToday)
            }
        }
    }
    
    // MARK: - Most Reviews This Week
    private var mostReviewedSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Most Reviews This Week")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
                
                Button("See All") {
                    // TODO: Navigate to full list
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.blue)
            }
            .padding(.horizontal, 16)
            
            if viewModel.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else if viewModel.mostReviewedToday.isEmpty {
                Text("No songs reviewed this week yet")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.gray)
                    .padding(.horizontal, 20)
            } else {
                horizontalSongScroll(songs: viewModel.mostReviewedToday)
            }
        }
    }
    
    // MARK: - Review Spotlights
    private var mostLikedReviewSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Review Spotlights")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
                
                Button("See All") {
                    // TODO: Navigate to full list
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.blue)
            }
            .padding(.horizontal, 16)
            
            if viewModel.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else if let mostLikedReview = viewModel.mostLikedReviewToday {
                MostLikedReviewCard(
                    mostLikedReview: mostLikedReview,
                    onUserTapped: {
                        if let profile = mostLikedReview.review.user {
                            self.selectedProfileId = profile.id
                        }
                    },
                    onCardTapped: {
                        if let user = mostLikedReview.review.user {
                            self.selectedReviewItem = .review(mostLikedReview.review, user)
                        }
                    }
                )
                .padding(.horizontal, 16)
                .padding(.vertical, 2)
            } else {
                Text("No review spotlights this week yet")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.gray)
                    .padding(.horizontal, 20)
            }
        }
    }
    
    // MARK: - Horizontal Song Scroll
    private func horizontalSongScroll(songs: [PopularSongDaily]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(songs.prefix(10)) { popularSong in
                    AlbumArtworkCard(popularSong: popularSong)
                }
            }
            .padding(.horizontal, 20)
            .padding(.trailing, 40) // Extra padding for overhang effect
        }
    }
}

// MARK: - Album Artwork Card
struct AlbumArtworkCard: View {
    let popularSong: PopularSongDaily
    
    var body: some View {
        NavigationLink(destination: NewSongDetailView(song: popularSong.song)) {
            VStack(alignment: .leading, spacing: 8) {
                // Album artwork with friend avatars overlay
                ZStack(alignment: .bottomTrailing) {
                    MusicArtworkView(song: popularSong.song)
                        .frame(width: 120, height: 120)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    
                    // Friend avatars overlay
                    FriendAvatarsView(users: popularSong.friendsWhoListened.map(User.init))
                        .padding(.bottom, 6)
                        .padding(.trailing, 6)
                    
                    // Metric count badge (e.g., listens or reviews)
                    if popularSong.metricCount > 0 {
                        Text("\(popularSong.metricCount)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(4)
                            .background(Color.black.opacity(0.7))
                            .clipShape(Circle())
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .padding(6)
                    }
                }
                
                // Song info
                VStack(alignment: .leading, spacing: 2) {
                    Text(popularSong.song.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(popularSong.song.artist)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .frame(width: 120, alignment: .leading)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Most Liked Review Card (Simplified using UnifiedReviewView)
struct MostLikedReviewCard: View {
    let mostLikedReview: MostLikedReview
    var onUserTapped: () -> Void
    var onCardTapped: () -> Void
    
    var body: some View {
        FeedReviewCard(
            favorite: mostLikedReview.review,
            profile: mostLikedReview.review.user,
            onUserTapped: onUserTapped,
            onCardTapped: onCardTapped
        )
        .padding(16)
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
} 
