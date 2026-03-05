import SwiftUI

// MARK: - User Content Views (Read-only versions)

struct UserListensWrappedView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @State private var showSongsHistory = false
    @State private var showAlbumsHistory = false
    @State private var showArtistsHistory = false
    @State private var currentPage = 0
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedAlbumForDetail: Album? = nil
    @State private var selectedArtistForDetail: IdentifiableString? = nil
    
    var body: some View {
        VStack(spacing: 0) {
            horizontalScrollContent
            pageIndicators
        }

        .onAppear {
            Task {
                // Only update filters, don't fetch data again since it's already loaded by parent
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
        .fullScreenCover(item: $selectedSongForDetail) { song in
            NavigationStack {
                NewSongDetailView(song: song)
            }
        }
        .fullScreenCover(item: $selectedAlbumForDetail) { album in
            NavigationStack {
                AlbumDetailView(album: album)
            }
        }
        .fullScreenCover(item: $selectedArtistForDetail) { artist in
            NavigationStack {
                ArtistDetailView(artistName: artist.value)
            }
        }
    }
    
    @ViewBuilder
    private var horizontalScrollContent: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    artistsSection
                    songsSection
                    albumsSection
                }
            }
            .coordinateSpace(name: "scroll")
            .scrollTargetBehavior(.paging)
        }
    }
    
    @ViewBuilder
    private var artistsSection: some View {
        Group {
            if viewModel.isLoading {
                LoadingPlaceholderSection(title: "Top Artists")
            } else {
                TopMusicSection(
                    title: "Top Artists",
                    items: Array(viewModel.artistDisplayItems.prefix(5)),
                    onSeeMore: { showArtistsHistory = true },
                    onItemTapped: { item in
                        if let artistItem = item as? ArtistDisplayItem {
                            selectedArtistForDetail = IdentifiableString(artistItem.artistName)
                        } else {
                        }
                    }
                )
            }
        }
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
    }
    
    @ViewBuilder
    private var songsSection: some View {
        Group {
            if viewModel.isLoading {
                LoadingPlaceholderSection(title: "Top Songs")
            } else {
                TopMusicSection(
                    title: "Top Songs",
                    items: Array(viewModel.songDisplayItems.prefix(5)),
                    onSeeMore: { showSongsHistory = true },
                    onItemTapped: { item in
                        if let songItem = item as? SongDisplayItem {
                            selectedSongForDetail = songItem.song
                        } else {
                        }
                    }
                )
            }
        }
        .id("songs")
    }
    
    @ViewBuilder
    private var albumsSection: some View {
        Group {
            if viewModel.isLoading {
                LoadingPlaceholderSection(title: "Top Albums")
            } else {
                TopMusicSection(
                    title: "Top Albums",
                    items: Array(viewModel.albumDisplayItems.prefix(5)),
                    onSeeMore: { showAlbumsHistory = true },
                    onItemTapped: { item in
                        if let albumItem = item as? AlbumDisplayItem {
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
                            selectedAlbumForDetail = album
                        } else {
                        }
                    }
                )
            }
        }
        .id("albums")
    }
    
    @ViewBuilder
    private var pageIndicators: some View {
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
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
    

}
