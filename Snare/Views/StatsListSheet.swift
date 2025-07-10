import SwiftUI

// Shared sheet view for displaying stats
struct StatsListSheet: View {
    let title: String
    let items: [StatsListItem]
    @Environment(\.dismiss) private var dismiss
    
    init(title: String, items: [StatsListItem]) {
        self.title = title
        self.items = items
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                // Background gradient
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color(.systemBackground),
                        Color(.systemGray6).opacity(0.3)
                    ]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
                
                if items.isEmpty {
                    emptyStateView
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                StatsListItemView(item: item, rank: index + 1)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Image(systemName: "music.note.list")
                .font(.system(size: 64))
                .foregroundColor(.secondary.opacity(0.5))
            
            VStack(spacing: 8) {
                Text("No Data Available")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("Your listening history will appear here once you start listening to music.")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Stats List Item View
struct StatsListItemView: View {
    let item: StatsListItem
    let rank: Int
    
    var body: some View {
        HStack(spacing: 16) {
            // Rank Badge
            ZStack {
                Circle()
                    .fill(rankColor.opacity(0.1))
                    .frame(width: 40, height: 40)
                
                Text("\(rank)")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(rankColor)
            }
            
            // Content
            HStack(spacing: 12) {
                // Artwork/Icon
                artworkView
                
                // Text Content
                VStack(alignment: .leading, spacing: 4) {
                    Text(itemTitle)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(2)
                    
                    Text(itemSubtitle)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                Spacer()
                
                // Play Count
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(playCount)")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(rankColor)
                    
                    Text(playCount == 1 ? "play" : "plays")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
    }
    
    // MARK: - Computed Properties
    private var rankColor: Color {
        switch rank {
        case 1: return .orange
        case 2: return .gray
        case 3: return .brown
        default: return .blue
        }
    }
    
    private var itemTitle: String {
        switch item {
        case .song(let song): return song.title
        case .album(let album): return album.albumDisplay
        case .artist(let artist): return artist.artistDisplay
        }
    }
    
    private var itemSubtitle: String {
        switch item {
        case .song(let song): return song.artist
        case .album(let album): return album.artistDisplay
        case .artist: return "Artist"
        }
    }
    
    private var playCount: Int {
        switch item {
        case .song(let song): return song.playCount
        case .album(let album): return album.playCount
        case .artist(let artist): return artist.playCount
        }
    }
    
    // MARK: - Artwork View
    @ViewBuilder
    private var artworkView: some View {
        switch item {
        case .song(let song):
            if !song.albumArtUrl.isEmpty {
                CachedAsyncImage(urlString: song.albumArtUrl) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    ZStack {
                        Color(.systemGray5)
                        Image(systemName: "music.note")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                }
                .frame(width: 56, height: 56)
                .cornerRadius(12)
            } else {
                placeholderArtwork(icon: "music.note", color: .blue)
            }
            
        case .album(let album):
            if !album.artworkUrl.isEmpty {
                CachedAsyncImage(urlString: album.artworkUrl) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    ZStack {
                        Color(.systemGray5)
                        Image(systemName: "opticaldisc")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                }
                .frame(width: 56, height: 56)
                .cornerRadius(12)
            } else {
                placeholderArtwork(icon: "opticaldisc", color: .purple)
            }
            
        case .artist:
            placeholderArtwork(icon: "person.2.fill", color: .green)
        }
    }
    
    private func placeholderArtwork(icon: String, color: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(color.opacity(0.1))
                .frame(width: 56, height: 56)
            
            Image(systemName: icon)
                .font(.system(size: 24, weight: .medium))
                .foregroundColor(color)
        }
    }
}

#Preview {
    StatsListSheet(
        title: "Top Songs",
        items: [
            .song(SongWithPlays(
                id: "1",
                title: "Bohemian Rhapsody",
                artist: "Queen",
                album: "A Night at the Opera",
                albumArtUrl: "",
                playCount: 150
            )),
            .album(AlbumWithPlays(
                album: "Dark Side of the Moon",
                artist: "Pink Floyd",
                artworkUrl: "",
                playCount: 89
            )),
            .artist(ArtistWithPlays(
                artist: "The Beatles",
                playCount: 234
            ))
        ]
    )
} 