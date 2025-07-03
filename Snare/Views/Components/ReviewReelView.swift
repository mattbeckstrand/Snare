import SwiftUI

struct ReviewReelView: View {
    let feedItem: FeedItem
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var profileVM = ProfileViewModel.shared
    @State private var isFavorited = false
    
    // Extracted values
    private var review: UserFavorite? {
        if case .review(let fav, _) = feedItem {
            return fav
        }
        return nil
    }
    private var profile: Profile? {
        if case .review(_, let prof) = feedItem {
            return prof
        }
        return nil
    }
    private var song: Song? {
        review?.song
    }
    private var songTitle: String { song?.title ?? review?.title ?? "Unknown" }
    private var artistName: String { song?.artist ?? review?.artist ?? "Unknown" }
    private var albumName: String { song?.album ?? review?.album ?? "" }
    private var artworkURL: String { song?.albumArtUrl ?? "" }
    private var reviewText: String { review?.review ?? "" }
    
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(spacing: 24) {
                    artworkSection
                    metaSection
                    reviewSection
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
            }
            // Global vertical icon stack in bottom-right
            iconStack
                .padding(.trailing, 24)
                .padding(.bottom, 80)
        }
        .ignoresSafeArea(edges: .bottom)
        .onAppear { updateFavState() }
        .gesture(
            DragGesture()
                .onEnded { value in
                    if value.translation.height > 120 {
                        dismiss()
                    }
                }
        )
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
    
    // MARK: - Sections
    private var artworkSection: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let song = song {
                    MusicArtworkView(song: song)
                } else {
                    MusicArtworkView(artworkURL: artworkURL, appleMusicId: song?.appleMusicId, spotifyId: song?.spotifyId)
                }
            }
            .frame(width: 300, height: 300)
            .cornerRadius(20)
            .shadow(radius: 6)
        }
    }
    
    private var metaSection: some View {
        VStack(spacing: 4) {
            Text(songTitle)
                .font(.title2).fontWeight(.bold)
                .multilineTextAlignment(.center)
            Text(artistName)
                .font(.headline).foregroundColor(.secondary)
            if !albumName.isEmpty {
                Text(albumName)
                    .font(.subheadline).foregroundColor(.gray)
            }
        }
        .frame(maxWidth: .infinity)
    }
    
    private var reviewSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let profile = profile {
                HStack(alignment: .center, spacing: 12) {
                    ProfileAvatar.small(avatarUrl: profile.avatar_url)
                    Text(reviewText)
                        .font(.body)
                }
            } else {
                Text(reviewText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    // MARK: - Favorite Logic
    private func updateFavState() {
        if let song = song {
            isFavorited = profileVM.favoriteSongs.contains(where: { $0.id == song.id })
        }
    }
    private func toggleFavorite() {
        guard let song = song else { return }
        isFavorited.toggle()
        Task {
            if isFavorited {
                await profileVM.addFavoriteSong(song)
            } else {
                await profileVM.removeFavoriteSong(song)
            }
        }
    }
    
    // Global icon stack
    private var iconStack: some View {
        VStack(spacing: 24) {
            Button {
                toggleFavorite()
            } label: {
                Image(systemName: isFavorited ? "heart.fill" : "heart")
                    .font(.system(size: 30))
                    .foregroundColor(isFavorited ? .red : .primary)
            }
            Button {
                // comments action placeholder
            } label: {
                Image(systemName: "bubble.right")
                    .font(.system(size: 28))
                    .foregroundColor(.primary)
            }
            Button {
                // share action placeholder
            } label: {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 28))
                    .foregroundColor(.primary)
            }
        }
    }
}

// Preview dummy
struct ReviewReelView_Previews: PreviewProvider {
    static var previews: some View {
        Text("Preview")
    }
} 