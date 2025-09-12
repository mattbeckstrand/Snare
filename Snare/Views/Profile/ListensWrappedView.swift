import SwiftUI

struct ListensWrappedView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @State private var showSongsHistory = false
    @State private var showAlbumsHistory = false
    @State private var showArtistsHistory = false
    @State private var currentPage = 0
    
    var body: some View {
        VStack(spacing: 0) {
            let isLoadingAny = viewModel.isLoadingTopArtists || viewModel.isLoadingTopAlbums || (viewModel.isLoading && viewModel.songDisplayItems.isEmpty)
            let hasAnyData = !(viewModel.artistDisplayItems.isEmpty && viewModel.songDisplayItems.isEmpty && viewModel.albumDisplayItems.isEmpty)
            
            if isLoadingAny || hasAnyData {
            // Horizontal scrolling sections
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        // Top Artists Section
                        TopMusicSection(
    title: "Top Artists",
    items: viewModel.isLoadingTopArtists ? [] : Array(viewModel.artistDisplayItems.prefix(5)),
    isLoading: viewModel.isLoadingTopArtists,
                            onSeeMore: { showArtistsHistory = true },
                            onItemTapped: nil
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
    isLoading: viewModel.isLoading && viewModel.songDisplayItems.isEmpty,
                            onSeeMore: { showSongsHistory = true },
                            onItemTapped: nil
                        )
                        .id("songs")
                        
                        // Top Albums Section
                        TopMusicSection(
    title: "Top Albums",
    items: viewModel.isLoadingTopAlbums ? [] : Array(viewModel.albumDisplayItems.prefix(5)),
    isLoading: viewModel.isLoadingTopAlbums,
                            onSeeMore: { showAlbumsHistory = true },
                            onItemTapped: nil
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
                    .fill(currentPage == 0 ? AppColors.accent : Color.secondary.opacity(0.25))
                    .frame(width: 8, height: 8)
                Circle()
                    .fill(currentPage == 1 ? AppColors.accent : Color.secondary.opacity(0.25))
                    .frame(width: 8, height: 8)
                Circle()
                    .fill(currentPage == 2 ? AppColors.accent : Color.secondary.opacity(0.25))
                    .frame(width: 8, height: 8)
            }
            .padding(.top, 25)
            .padding(.bottom, 4)

            }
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
    let isLoading: Bool
    let onSeeMore: () -> Void
    let onItemTapped: ((T) -> Void)?
    @State private var selectedItem: T? = nil
    
    init(title: String,
         items: [T],
         isLoading: Bool = false,
         onSeeMore: @escaping () -> Void,
         onItemTapped: ((T) -> Void)? = nil) {
        self.title = title
        self.items = items
        self.isLoading = isLoading
        self.onSeeMore = onSeeMore
        self.onItemTapped = onItemTapped
    }
    
    private let sectionHeight: CGFloat = 400
    
    // MARK: - Visual Design Helpers
    private var sectionGradient: LinearGradient {
        let colors: [Color]
        switch title {
        case "Top Artists":
            colors = [Color.purple, Color.pink]
        case "Top Songs":
            colors = [Color.teal, Color.blue]
        case "Top Albums":
            colors = [Color.orange, Color.red]
        default:
            colors = [Color.gray.opacity(0.7), Color.gray]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Section Header - matching display name font style
            HStack {
                Text(title)
                    .appTextStyle(.sectionTitle)
                    .fontWeight(.bold)
                    .overlay(
                        sectionGradient
                            .mask(
                                Text(title)
                                    .appTextStyle(.sectionTitle)
                                    .fontWeight(.bold)
                            )
                    )
                    .foregroundColor(.clear)
                
                Spacer()
                
                Button(action: onSeeMore) {
                    Text("See All")
                        .appTextStyle(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
                        )
                        .foregroundColor(.primary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            
            // Items List
            if isLoading {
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
            } else if items.isEmpty {
                EmptyStateView(title: title)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 20)
                    .padding(.top, 70)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        TopMusicRow(item: item, rank: index + 1) {
                            if let onItemTapped = onItemTapped {
                                onItemTapped(item)
                            } else {
                                selectedItem = item
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        // .padding(.top, 20) // REMOVED: This was causing the large unwanted gap.
        .frame(width: UIScreen.main.bounds.width, height: sectionHeight, alignment: .top) // Ensure fixed height, top-aligned
        .background(Color.clear)
        .background(
            Group {
                if onItemTapped == nil {
                    NavigationLink(
                        destination: destinationView(for: selectedItem),
                        isActive: Binding(
                            get: { selectedItem != nil },
                            set: { isActive in
                                if !isActive {
                                    selectedItem = nil
                                }
                            }
                        ),
                        label: { EmptyView() }
                    )
                    .opacity(0)
                } else {
                    EmptyView()
                }
            }
        )
    }
    
    @ViewBuilder
    private func destinationView(for anyItem: T?) -> some View {
        if let anyItem = anyItem {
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
        } else {
            EmptyView()
        }
    }
}

struct TopMusicRow<T: Identifiable>: View {
    let item: T
    let rank: Int
    let onRowTapped: (() -> Void)?
    
    init(item: T, rank: Int, onRowTapped: (() -> Void)? = nil) {
        self.item = item
        self.rank = rank
        self.onRowTapped = onRowTapped
    }
    
    // MARK: - Visual helpers
    private var rowGradient: LinearGradient {
        let colors: [Color]
        if item is ArtistDisplayItem {
            colors = [Color.purple, Color.pink]
        } else if item is AlbumDisplayItem {
            colors = [Color.orange, Color.red]
        } else {
            colors = [Color.teal, Color.blue]
        }
        return LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
    }
    
    private var badgeBackground: Color { Color.secondary.opacity(0.15) }
    
    var body: some View {
        // Exact same code as TopSongRowView from discovery page, with aesthetic upgrades
        HStack(spacing: 10) {
            // Rank indicator
            Text("\(rank)")
                .appTextStyle(.caption)
                .fontWeight(.bold)
                .foregroundColor(.primary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule(style: .continuous)
                        .fill(rowGradient.opacity(0.5))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
                )

            // Album artwork
            if let songItem = item as? SongDisplayItem {
                ArtworkView(item: .song(songItem.song))
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .shadow(color: Color.black.opacity(0.2), radius: 6, x: 0, y: 4)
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
                ArtworkView(item: .song(albumSong))
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .shadow(color: Color.black.opacity(0.2), radius: 6, x: 0, y: 4)
            } else if let artistItem = item as? ArtistDisplayItem {
                ArtworkView(item: .artist(name: artistItem.artistName, url: nil))
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .shadow(color: Color.black.opacity(0.2), radius: 6, x: 0, y: 4)
            }

            // Song details
            VStack(alignment: .leading, spacing: 1) {
                if let songItem = item as? SongDisplayItem {
                    Text(songItem.song.title)
                        .appTextStyle(.headline)
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    Text(songItem.song.artist)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                } else if let albumItem = item as? AlbumDisplayItem {
                    Text(albumItem.albumName)
                        .appTextStyle(.headline)
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    Text(albumItem.artistName)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                } else if let artistItem = item as? ArtistDisplayItem {
                    Text(artistItem.artistName)
                        .appTextStyle(.headline)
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
            HStack(spacing: 4) {
                Image(systemName: "headphones")
                    .appTextStyle(.caption)
                Text("\(playCount)")
                    .appTextStyle(.caption)
            }
            .foregroundColor(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(badgeBackground)
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
            )
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture {
            onRowTapped?()
        }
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
                .appTextStyle(.display)
                .appForeground(AppColors.accent)
            
            Text("No listening data yet")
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
        .padding(.top, 5)
        .frame(width: UIScreen.main.bounds.width, height: sectionHeight)
        .redacted(reason: .placeholder)
    }
} 
