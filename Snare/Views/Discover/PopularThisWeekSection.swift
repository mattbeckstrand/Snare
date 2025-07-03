import SwiftUI

struct PopularThisWeekSection: View {
    @ObservedObject var viewModel: DiscoverViewModel = DiscoverViewModel.shared
    
    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            // Most Listened Today Section
            mostListenedSection
            
            // Most Reviews Today Section
            mostReviewedSection
            
            // Most Liked Review Today Section
            mostLikedReviewSection
        }
    }
    
    // MARK: - Most Listened Today
    private var mostListenedSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Most Listened Today")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
                
                Button("See All") {
                    // TODO: Navigate to full list
                    print("See All Most Listened tapped")
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.blue)
            }
            .padding(.horizontal, 20)
            
            if viewModel.isLoadingDaily {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else if viewModel.mostListenedToday.isEmpty {
                Text("No songs played today yet")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.gray)
                    .padding(.horizontal, 20)
            } else {
                horizontalSongScroll(songs: viewModel.mostListenedToday)
            }
        }
    }
    
    // MARK: - Most Reviews Today
    private var mostReviewedSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Most Reviews Today")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
                
                Button("See All") {
                    // TODO: Navigate to full list
                    print("See All Most Reviews tapped")
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.blue)
            }
            .padding(.horizontal, 20)
            
            if viewModel.isLoadingDaily {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else if viewModel.mostReviewedToday.isEmpty {
                Text("No songs reviewed today yet")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.gray)
                    .padding(.horizontal, 20)
            } else {
                horizontalSongScroll(songs: viewModel.mostReviewedToday)
            }
        }
    }
    
    // MARK: - Most Liked Review Today
    private var mostLikedReviewSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Most Liked Review Today")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
                
                Button("See All") {
                    // TODO: Navigate to full list
                    print("See All Most Liked Reviews tapped")
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.blue)
            }
            .padding(.horizontal, 20)
            
            if viewModel.isLoadingDaily {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else if let mostLikedReview = viewModel.mostLikedReviewToday {
                MostLikedReviewCard(mostLikedReview: mostLikedReview)
                    .padding(.horizontal, 20)
            } else {
                Text("No liked reviews today yet")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.gray)
                    .padding(.horizontal, 20)
            }
        }
    }
    
    // MARK: - Horizontal Song Scroll
    private func horizontalSongScroll(songs: [Song]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(songs.prefix(10)) { song in
                    AlbumArtworkCard(song: song)
                }
            }
            .padding(.horizontal, 20)
            .padding(.trailing, 40) // Extra padding for overhang effect
        }
    }
}

// MARK: - Album Artwork Card
struct AlbumArtworkCard: View {
    let song: Song
    @State private var selectedSong: Song? = nil
    
    var body: some View {
        Button(action: {
            selectedSong = song
        }) {
            VStack(alignment: .leading, spacing: 8) {
                // Album artwork
                CachedAsyncImage(urlString: song.albumArtUrl) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 20))
                                .foregroundColor(.gray)
                        )
                }
                .frame(width: 120, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                // Song info
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(song.artist)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .frame(width: 120, alignment: .leading)
            }
        }
        .buttonStyle(PlainButtonStyle())
        .sheet(item: $selectedSong) { song in
            SongPreviewModal(
                song: song,
                isOwner: false,
                isPresented: .constant(true),
                onAddReview: { },
                onViewDetails: {
                    selectedSong = nil
                },
                onShare: {
                    selectedSong = nil
                },
                onAddToFavorites: {
                    Task {
                        await ProfileViewModel.shared.addFavoriteSong(song)
                    }
                }
            )
        }
    }
}

// MARK: - Most Liked Review Card
struct MostLikedReviewCard: View {
    let mostLikedReview: MostLikedReview
    @State private var selectedSong: Song? = nil
    
    var body: some View {
        Button(action: {
            selectedSong = mostLikedReview.song
        }) {
            VStack(alignment: .leading, spacing: 12) {
                // Song header with artwork
                HStack(spacing: 12) {
                    CachedAsyncImage(urlString: mostLikedReview.song.albumArtUrl) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Rectangle()
                            .fill(Color.gray.opacity(0.1))
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 16))
                                    .foregroundColor(.gray)
                            )
                    }
                    .frame(width: 60, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(mostLikedReview.song.title)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        
                        Text(mostLikedReview.song.artist)
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        
                        if let username = mostLikedReview.review.user?.username {
                            Text("Review by @\(username)")
                                .font(.system(size: 12))
                                .foregroundColor(.blue)
                        }
                    }
                    
                    Spacer()
                }
                
                // Review content
                if let reviewText = mostLikedReview.review.review, !reviewText.isEmpty {
                    Text(reviewText)
                        .font(.system(size: 14))
                        .foregroundColor(.primary)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                
                // Rating stars if available
                if let rating = mostLikedReview.review.rating, rating > 0 {
                    HStack(spacing: 2) {
                        ForEach(0..<5) { index in
                            Image(systemName: index < rating ? "star.fill" : "star")
                                .font(.system(size: 12))
                                .foregroundColor(index < rating ? .yellow : .gray.opacity(0.3))
                        }
                    }
                }
                
                // Like count
                HStack {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.red)
                    
                    Text("\(mostLikedReview.likeCount) likes")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Spacer()
                }
            }
            .padding(16)
            .background(Color(.systemGray6))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
        .sheet(item: $selectedSong) { song in
            SongPreviewModal(
                song: song,
                isOwner: false,
                isPresented: .constant(true),
                onAddReview: { },
                onViewDetails: {
                    selectedSong = nil
                },
                onShare: {
                    selectedSong = nil
                },
                onAddToFavorites: {
                    Task {
                        await ProfileViewModel.shared.addFavoriteSong(song)
                    }
                }
            )
        }
    }
} 