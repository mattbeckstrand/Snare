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
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        // Top Artists Section
                        TopMusicSection(
                            title: "Top Artists",
                            items: viewModel.isLoadingTopArtists ? [] : Array(viewModel.artistDisplayItems.prefix(5)),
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
                            items: Array(viewModel.songDisplayItems.prefix(5)),
                            onSeeMore: { showSongsHistory = true }
                        )
                        .id("songs")
                        
                        // Top Albums Section
                        TopMusicSection(
                            title: "Top Albums",
                            items: viewModel.isLoadingTopAlbums ? [] : Array(viewModel.albumDisplayItems.prefix(5)),
                            onSeeMore: { showAlbumsHistory = true }
                        )
                        .id("albums")
                    }
                }
                .coordinateSpace(name: "scroll")
                .scrollTargetBehavior(.paging)
            }
            
            // Page indicators - centered
            HStack(spacing: 8) {
                Circle()
                    .fill(currentPage == 0 ? Color.blue : Color.secondary.opacity(0.3))
                    .frame(width: 8, height: 8)
                Circle()
                    .fill(currentPage == 1 ? Color.blue : Color.secondary.opacity(0.3))
                    .frame(width: 8, height: 8)
                Circle()
                    .fill(currentPage == 2 ? Color.blue : Color.secondary.opacity(0.3))
                    .frame(width: 8, height: 8)
            }
            .padding(.top, 12)
            .padding(.bottom, 4)
        }
        .onAppear {
            Task {
                await viewModel.fetchListeningHistory()
                viewModel.updateSelectedFilters(timePeriod: .thirtyDays, contentType: nil)
            }
        }
        .sheet(isPresented: $showSongsHistory) {
            ModernListeningHistoryView(viewModel: viewModel)
                .onAppear {
                    viewModel.updateSelectedFilters(timePeriod: nil, contentType: ListeningHistoryContentType.songs)
                }
        }
        .sheet(isPresented: $showAlbumsHistory) {
            ModernListeningHistoryView(viewModel: viewModel)
                .onAppear {
                    viewModel.updateSelectedFilters(timePeriod: nil, contentType: ListeningHistoryContentType.albums)
                }
        }
        .sheet(isPresented: $showArtistsHistory) {
            ModernListeningHistoryView(viewModel: viewModel)
                .onAppear {
                    viewModel.updateSelectedFilters(timePeriod: nil, contentType: ListeningHistoryContentType.artists)
                }
        }
    }
}

struct TopMusicSection<T: Identifiable>: View {
    let title: String
    let items: [T]
    let onSeeMore: () -> Void
    private let sectionHeight: CGFloat = 360 // Fixed height to prevent layout jump
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Section Header - matching display name font style
            HStack {
                Text(title)
                    .appTextStyle(.sectionTitle)
                    .fontWeight(.bold)
                
                Spacer()
                
                Button(action: onSeeMore) {
                    Text("See All")
                        .appTextStyle(.secondary)
                        .foregroundColor(.black)
                }
            }
            .padding(.horizontal, 20)
            
            // Items List
            if items.isEmpty {
                // Placeholder skeleton rows to reserve space
                VStack(spacing: 8) {
                    ForEach(0..<5, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(.systemGray5))
                            .frame(height: 52)
                            .redacted(reason: .placeholder)
                    }
                }
                .padding(.horizontal, 20)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        NavigationLink(destination: destinationView(for: item)) {
                            TopMusicRow(item: item, rank: index + 1)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .padding(.top, 20) // Added padding between stats banner and top sections
        .frame(width: UIScreen.main.bounds.width, height: sectionHeight) // Ensure fixed height
    }
    
    @ViewBuilder
    private func destinationView(for anyItem: T) -> some View {
        if let songItem = anyItem as? SongDisplayItem {
            NewSongDetailView(song: songItem.song)
        } else if let albumItem = anyItem as? AlbumDisplayItem {
            let album = Album(
                id: UUID(),
                title: albumItem.albumName,
                artist: albumItem.artistName,
                artworkUrl: albumItem.albumArtUrl,
                releaseDate: nil,
                totalTracks: nil,
                genres: nil,
                createdAt: Date(),
                appleMusicId: nil,
                spotifyId: nil,
                previewUrl: nil,
                externalUrls: nil
            )
            AlbumDetailView(album: album)
        } else if let artistItem = anyItem as? ArtistDisplayItem {
            ArtistDetailView(artistName: artistItem.artistName)
        } else {
            EmptyView()
        }
    }
}

struct TopMusicRow<T: Identifiable>: View {
    let item: T
    let rank: Int
    
    var body: some View {
        // Exact same code as TopSongRowView from discovery page
        HStack(spacing: 8) {
            // Rank indicator
            Text("\(rank)")
                .appTextStyle(.secondary)
                .foregroundColor(.black)
                .frame(width: 22, alignment: .leading)

            // Album artwork
            if let songItem = item as? SongDisplayItem {
                MusicArtworkView(song: songItem.song)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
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
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            } else if let artistItem = item as? ArtistDisplayItem {
                ArtistArtworkView(artistName: artistItem.artistName)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 22))
            }

            // Song details
            VStack(alignment: .leading, spacing: 1) {
                if let songItem = item as? SongDisplayItem {
                    Text(songItem.song.title)
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    Text(songItem.song.artist)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                } else if let albumItem = item as? AlbumDisplayItem {
                    Text(albumItem.albumName)
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    Text(albumItem.artistName)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                } else if let artistItem = item as? ArtistDisplayItem {
                    Text(artistItem.artistName)
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    if !artistItem.topSong.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text("Top: \(artistItem.topSong)")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer()

            // Listen count
            HStack(spacing: 3) {
                Image(systemName: "headphones")
                    .appTextStyle(.caption)
                    .foregroundColor(.gray)
                Text("\(playCount)")
                    .appTextStyle(.caption)
                    .foregroundColor(.gray)
            }
        }
        .padding(.vertical, 4)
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

struct LoadingPlaceholderSection: View {
    let title: String
    private let sectionHeight: CGFloat = 360 // Match TopMusicSection height
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Section Header
            HStack {
                Text(title)
                    .appTextStyle(.sectionTitle)
                    .fontWeight(.bold)
                
                Spacer()
                
                Text("See All")
                    .appTextStyle(.secondary)
                    .foregroundColor(.black.opacity(0.5))
            }
            .padding(.horizontal, 20)
            
            // Placeholder skeleton rows
            VStack(spacing: 8) {
                ForEach(0..<5, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(.systemGray5))
                        .frame(height: 52)
                        .redacted(reason: .placeholder)
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.top, 20)
        .frame(width: UIScreen.main.bounds.width, height: sectionHeight)
    }
}

struct EmptyStateView: View {
    let title: String
    
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note.list")
                .appTextStyle(.display)
                .appForeground(AppColors.secondary)
            
            Text("No \(title.lowercased()) yet")
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}

#Preview {
    ListensWrappedView(viewModel: ProfileViewModel.shared)
}

struct LoadingPlaceholderSection: View {
    let title: String
    private let sectionHeight: CGFloat = 360 // Same height as TopMusicSection
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Section Header
            HStack {
                Text(title)
                    .appTextStyle(.sectionTitle)
                    .fontWeight(.bold)
                
                Spacer()
                
                Text("See All")
                    .appTextStyle(.secondary)
                    .foregroundColor(.gray.opacity(0.5))
            }
            .padding(.horizontal, 20)
            
            // Loading skeleton rows
            VStack(spacing: 8) {
                ForEach(0..<5, id: \.self) { _ in
                    HStack(spacing: 8) {
                        // Rank placeholder
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color(.systemGray5))
                            .frame(width: 22, height: 16)
                        
                        // Artwork placeholder
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color(.systemGray5))
                            .frame(width: 44, height: 44)
                        
                        // Text placeholders
                        VStack(alignment: .leading, spacing: 4) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color(.systemGray5))
                                .frame(height: 16)
                            
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color(.systemGray5))
                                .frame(height: 12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        
                        Spacer()
                        
                        // Count placeholder
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color(.systemGray5))
                            .frame(width: 40, height: 12)
                    }
                    .padding(.vertical, 4)
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.top, 20)
        .frame(width: UIScreen.main.bounds.width, height: sectionHeight)
        .redacted(reason: .placeholder)
    }
} 
