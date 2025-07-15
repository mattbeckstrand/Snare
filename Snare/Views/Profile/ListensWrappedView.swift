import SwiftUI

struct ListensWrappedView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @State private var showSongsHistory = false
    @State private var showAlbumsHistory = false
    @State private var showArtistsHistory = false
    @State private var currentPage = 0
    
    var body: some View {
        VStack(spacing: 0) {
            // Horizontal scrolling sections
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: true) {
                    HStack(spacing: 0) {
                        // Top Artists Section
                        TopMusicSection(
                            title: "Top Artists",
                            icon: "person.circle", 
                            items: Array(viewModel.artistDisplayItems.prefix(5)),
                            onSeeMore: { showArtistsHistory = true }
                        )
                        .id("artists")
                        .background(
                            GeometryReader { geometry in
                                Color.clear
                                    .preference(key: ScrollOffsetPreferenceKey.self, value: geometry.frame(in: .named("scroll")).minX)
                                    .onPreferenceChange(ScrollOffsetPreferenceKey.self) { value in
                                        let screenWidth = UIScreen.main.bounds.width
                                        let page = Int(round(-value / screenWidth))
                                        currentPage = max(0, min(2, page))
                                    }
                            }
                        )
                        
                        // Top Songs Section
                        TopMusicSection(
                            title: "Top Songs",
                            icon: "music.note",
                            items: Array(viewModel.songDisplayItems.prefix(5)),
                            onSeeMore: { showSongsHistory = true }
                        )
                        .id("songs")
                        
                        // Top Albums Section
                        TopMusicSection(
                            title: "Top Albums", 
                            icon: "rectangle.stack",
                            items: Array(viewModel.albumDisplayItems.prefix(5)),
                            onSeeMore: { showAlbumsHistory = true }
                        )
                        .id("albums")
                    }
                }
                .coordinateSpace(name: "scroll")
                .scrollIndicators(.visible, axes: .horizontal)
                .scrollTargetBehavior(.paging)
            }
            
            // Page indicators - centered
            HStack(spacing: 8) {
                Circle()
                    .fill(currentPage == 0 ? Color(hex: "#007AFF") : Color.secondary.opacity(0.3))
                    .frame(width: 8, height: 8)
                Circle()
                    .fill(currentPage == 1 ? Color(hex: "#007AFF") : Color.secondary.opacity(0.3))
                    .frame(width: 8, height: 8)
                Circle()
                    .fill(currentPage == 2 ? Color(hex: "#007AFF") : Color.secondary.opacity(0.3))
                    .frame(width: 8, height: 8)
            }
            .padding(.top, 16)
            .padding(.bottom, 8)
        }
        .onAppear {
            Task {
                await viewModel.fetchListeningHistory()
                viewModel.updateSelectedFilters(timePeriod: .thisMonth)
            }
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
        VStack(spacing: 20) {
            // Section Header
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(Color(hex: "#007AFF"))
                    
                    Text(title)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.primary)
                }
                
                Spacer()
                
                Button(action: onSeeMore) {
                    Text("Show All")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color(hex: "#007AFF"))
                }
            }
            .padding(.horizontal, 20)
            
            // Items List
            if items.isEmpty {
                EmptyStateView(title: title)
                    .padding(.horizontal, 20)
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        TopMusicRow(item: item, rank: index + 1)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .frame(width: UIScreen.main.bounds.width) // Full width for proper paging
    }
}

struct TopMusicRow<T: Identifiable>: View {
    let item: T
    let rank: Int
    
    var body: some View {
        HStack(spacing: 12) {
            // Rank number - simple text
            Text("\(rank)")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundColor(Color(hex: "#007AFF"))
                .frame(width: 24, alignment: .leading)
            
            // Artwork
            if let songItem = item as? SongDisplayItem {
                MusicArtworkView(song: songItem.song)
                    .frame(width: 50, height: 50)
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
                    .frame(width: 50, height: 50)
                    .cornerRadius(8)
            } else if let artistItem = item as? ArtistDisplayItem {
                ArtistArtworkView(artistName: artistItem.artistName)
                    .frame(width: 50, height: 50)
                    .cornerRadius(25)
            }
            
            // Content
            VStack(alignment: .leading, spacing: 2) {
                if let songItem = item as? SongDisplayItem {
                    Text(songItem.song.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(songItem.song.artist)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                } else if let albumItem = item as? AlbumDisplayItem {
                    Text(albumItem.albumName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(albumItem.artistName)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                } else if let artistItem = item as? ArtistDisplayItem {
                    Text(artistItem.artistName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text("Top: \(artistItem.topSong)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            
            Spacer()
            
            // Listen count with headphone icon
            HStack(spacing: 4) {
                Image(systemName: "headphones")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
                
                Text("\(playCount)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
    
    private var playCount: Int {
        if let songItem = item as? SongDisplayItem {
            return songItem.playCount
        } else if let albumItem = item as? AlbumDisplayItem {
            return albumItem.playCount
        } else if let artistItem = item as? ArtistDisplayItem {
            return artistItem.playCount
        }
        return 0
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
    }
}

#Preview {
    ListensWrappedView(viewModel: ProfileViewModel.shared)
} 
