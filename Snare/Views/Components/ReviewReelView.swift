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
    private var artworkURL: String {
        if let art = song?.albumArtUrl, !art.isEmpty { return art }
        // Fallback to metadata
        if let meta = review?.itemMetadata,
           let data = meta.data(using: .utf8),
           let dict = try? JSONDecoder().decode([String:String].self, from: data),
           let url = dict["albumArtUrl"], !url.isEmpty {
            return url
        }
        return ""
    }
    private var reviewText: String { review?.review ?? "" }
    
    var body: some View {
        NavigationStack {
            mainContent
        }
    }
    
    // Main content extracted
    private var mainContent: some View {
        ZStack(alignment: .topLeading) {
            // Main content layer
            contentLayer
            // Exit button
            Button(action: { dismiss() }) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.primary)
                    .frame(width: 32, height: 32)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .padding(.leading, 8)
            .padding(.top, 32)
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
            // Rating stars
            if let rating = review?.rating, rating > 0 {
                HStack(spacing: 2) {
                    ForEach(0..<5) { idx in
                        Image(systemName: idx < rating ? "star.fill" : "star")
                            .foregroundColor(.yellow)
                    }
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
    }
    
    private var reviewSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let profile = profile {
                VStack(alignment: .leading, spacing: 8) {
                    NavigationLink(destination: UserProfileView(userID: UUID(uuidString: profile.id) ?? UUID())) {
                        Text(profile.display_name ?? profile.username ?? "Unknown")
                            .font(.headline)
                            .foregroundColor(.primary)
                    }
                    Text(reviewText)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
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
                    .font(.system(size: 24))
                    .foregroundColor(isFavorited ? .red : .primary)
            }
            Button {
                // comments action placeholder
            } label: {
                Image(systemName: "bubble.right")
                    .font(.system(size: 22))
                    .foregroundColor(.primary)
            }
            Button {
                // share action placeholder
            } label: {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 22))
                    .foregroundColor(.primary)
            }
        }
    }
    
    // Extracted main layer to keep alignment
    private var contentLayer: some View {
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
                })
    }
}

// MARK: - Preview
struct ReviewReelView_Previews: PreviewProvider {
    static var previews: some View {
        Text("Preview")
    }
} 