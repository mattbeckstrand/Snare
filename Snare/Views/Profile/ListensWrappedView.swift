import SwiftUI

struct ListensWrappedView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @State private var showSongsHistory = false
    @State private var showAlbumsHistory = false
    @State private var showArtistsHistory = false
    
    var body: some View {
        VStack(spacing: 24) {
            // Header
            VStack(alignment: .leading, spacing: 8) {
                Text("Your Top Music")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                
                Text("Past 30 days")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            
            // Set time period to this month for top 5 data
            .onAppear {
                viewModel.updateSelectedFilters(timePeriod: .thisMonth)
            }
            
            // Top Songs Section
            TopMusicSection(
                title: "Top Songs",
                icon: "music.note",
                items: Array(viewModel.songDisplayItems.prefix(5)),
                onSeeMore: { showSongsHistory = true }
            )
            
            // Top Albums Section
            TopMusicSection(
                title: "Top Albums", 
                icon: "opticaldisc",
                items: Array(viewModel.albumDisplayItems.prefix(5)),
                onSeeMore: { showAlbumsHistory = true }
            )
            
            // Top Artists Section
            TopMusicSection(
                title: "Top Artists",
                icon: "person.circle", 
                items: Array(viewModel.artistDisplayItems.prefix(5)),
                onSeeMore: { showArtistsHistory = true }
            )
        }
        .sheet(isPresented: $showSongsHistory) {
            ModernListeningHistoryView(viewModel: viewModel)
                .onAppear {
                    viewModel.updateSelectedFilters(contentType: .songs)
                }
        }
        .sheet(isPresented: $showAlbumsHistory) {
            ModernListeningHistoryView(viewModel: viewModel)
                .onAppear {
                    viewModel.updateSelectedFilters(contentType: .albums)
                }
        }
        .sheet(isPresented: $showArtistsHistory) {
            ModernListeningHistoryView(viewModel: viewModel)
                .onAppear {
                    viewModel.updateSelectedFilters(contentType: .artists)
                }
        }
    }
}

struct TopMusicSection<T: Identifiable>: View {
    let title: String
    let icon: String
    let items: [T]
    let onSeeMore: () -> Void
    
    var body: some View {
        VStack(spacing: 16) {
            // Section Header
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(Color(hex: "#007AFF"))
                    
                    Text(title)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.primary)
                }
                
                Spacer()
                
                Button(action: onSeeMore) {
                    Text("See More")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color(hex: "#007AFF"))
                }
            }
            .padding(.horizontal, 20)
            
            // Items List
            if items.isEmpty {
                EmptyStateView(title: title)
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        TopMusicRow(item: item, rank: index + 1)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
}

struct TopMusicRow<T: Identifiable>: View {
    let item: T
    let rank: Int
    
    var body: some View {
        HStack(spacing: 16) {
            // Rank Badge
            ZStack {
                Circle()
                    .fill(rankColor(for: rank).opacity(0.1))
                    .frame(width: 32, height: 32)
                
                Text("\(rank)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(rankColor(for: rank))
            }
            
            // Artwork
            if let songItem = item as? SongDisplayItem {
                MusicArtworkView(song: songItem.song)
                    .frame(width: 48, height: 48)
                    .cornerRadius(8)
            } else if let albumItem = item as? AlbumDisplayItem {
                let albumSong = Song(
                    id: UUID(),
                    title: albumItem.albumName,
                    artist: albumItem.artistName,
                    album: albumItem.albumName,
                    albumArtUrl: albumItem.albumArtUrl,
                    duration: 0,
                    genre: nil,
                    releaseDate: nil,
                    createdAt: Date(),
                    spotifyId: nil,
                    appleMusicId: nil,
                    previewUrl: nil,
                    externalUrls: nil,
                    playedAt: nil,
                    isrc: nil
                )
                MusicArtworkView(song: albumSong)
                    .frame(width: 48, height: 48)
                    .cornerRadius(8)
            } else if let artistItem = item as? ArtistDisplayItem {
                ArtistArtworkView(artistName: artistItem.artistName)
                    .frame(width: 48, height: 48)
                    .cornerRadius(24)
            }
            
            // Content
            VStack(alignment: .leading, spacing: 2) {
                if let songItem = item as? SongDisplayItem {
                    Text(songItem.song.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(songItem.song.artist)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    Text("\(songItem.playCount) plays")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                } else if let albumItem = item as? AlbumDisplayItem {
                    Text(albumItem.albumName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(albumItem.artistName)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    Text("\(albumItem.playCount) plays")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                } else if let artistItem = item as? ArtistDisplayItem {
                    Text(artistItem.artistName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text("Top: \(artistItem.topSong)")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    Text("\(artistItem.playCount) plays")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.04), radius: 4, x: 0, y: 2)
        )
    }
    
    private func rankColor(for rank: Int) -> Color {
        switch rank {
        case 1: return Color(hex: "#FFD700") // Gold
        case 2: return Color(hex: "#C0C0C0") // Silver
        case 3: return Color(hex: "#CD7F32") // Bronze
        default: return Color(hex: "#007AFF")
        }
    }
}

struct EmptyStateView: View {
    let title: String
    
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note.list")
                .font(.system(size: 24, weight: .light))
                .foregroundColor(.secondary)
            
            Text("No \(title.lowercased()) yet")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemGray6))
        )
        .padding(.horizontal, 20)
    }
}

#Preview {
    ListensWrappedView(viewModel: ProfileViewModel.shared)
} 
