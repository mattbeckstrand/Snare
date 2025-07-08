import SwiftUI

// MARK: - Favorite Albums Section
struct FavoriteAlbumsSection: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @Binding var selectedAlbum: Album?
    @Binding var refreshTrigger: Bool
    @Binding var showAlbumReviews: Bool
    @Binding var startingAlbum: Album?
    var homeViewModel: HomeViewModel
    @State private var albumRatings: [String: Int] = [:]
    @State private var loadingTask: Task<Void, Never>?
    @State private var albumToDelete: Album?
    @State private var showDeleteConfirmation = false
    @State private var showReviewModal = false
    @State private var albumToReview: Album? = nil
    
    private var searchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.gray)
                .font(.system(size: 16))
            TextField("Search for albums...", text: $profileViewModel.albumSearchText)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .font(.system(size: 16, design: .rounded))
        }
        .padding(16)
        .background(Color.gray.opacity(0.06))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.gray.opacity(0.1), lineWidth: 1)
        )
        .padding(.horizontal, 24)
    }
    
    @ViewBuilder
    private var searchResults: some View {
        if profileViewModel.isSearchingAlbums {
            ProgressView()
                .padding(.leading, 24)
        } else if !profileViewModel.debouncedAlbumResults.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(profileViewModel.debouncedAlbumResults, id: \.id) { album in
                    AlbumSearchRow(
                        album: album,
                        isAlreadyFavorited: profileViewModel.favoriteAlbums.contains(where: { $0.id == album.id }),
                        onAdd: {
                            Task {
                                await profileViewModel.addFavoriteAlbum(album)
                                profileViewModel.albumSearchText = ""
                                profileViewModel.debouncedAlbumResults = []
                                profileViewModel.isAlbumSearchActive = false
                                albumToReview = album
                                showReviewModal = true
                                await profileViewModel.fetchFavorites()
                                await loadAlbumRatings()
                                await homeViewModel.refresh()
                            }
                        }
                    )
                }
            }
            .padding(.horizontal, 24)
        }
    }
    
    private var favoritesGrid: some View {
        Group {
            if profileViewModel.favoriteAlbums.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "opticaldisc")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No favorite albums yet")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    Text("Add albums you love to see them here")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 3), spacing: 1) {
                    ForEach(profileViewModel.favoriteAlbums, id: \.id) { album in
                        CompactFavoriteAlbumCard(
                            album: album,
                            rating: Binding(
                                get: { albumRatings[album.id.uuidString] ?? 0 },
                                set: { newRating in
                                    albumRatings[album.id.uuidString] = newRating
                                    Task {
                                        try? await UnifiedReviewService.shared.updateReview(for: album, review: nil, rating: newRating)
                                    }
                                }
                            ),
                            profileViewModel: profileViewModel,
                            onTap: {
                                startingAlbum = album
                                showAlbumReviews = true
                            },
                            onDelete: {
                                albumToDelete = album
                                showDeleteConfirmation = true
                            }
                        )
                    }
                }
            }
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if profileViewModel.isAlbumSearchActive || !profileViewModel.albumSearchText.isEmpty || profileViewModel.isSearchingAlbums {
                searchBar
            }
            searchResults
            favoritesGrid
        }
        .onAppear(perform: loadAlbumRatings)
        .onChange(of: profileViewModel.favoriteAlbums) { _ in loadAlbumRatings() }
        .onChange(of: albumRatings) { _ in }
        .onChange(of: refreshTrigger) { _ in loadAlbumRatings() }
        .alert(isPresented: $showDeleteConfirmation) {
            Alert(
                title: Text("Remove from Favorites"),
                message: Text("Are you sure you want to remove this album from your favorites?"),
                primaryButton: .destructive(Text("Remove")) {
                    if let album = albumToDelete {
                        Task {
                            await profileViewModel.removeFavoriteAlbum(album)
                            await loadAlbumRatings()
                        }
                    }
                },
                secondaryButton: .cancel()
            )
        }
        .sheet(isPresented: $showReviewModal) {
            if let album = albumToReview {
                UnifiedReviewView.create(
                    for: album,
                    isPresented: $showReviewModal,
                    onSuccess: {
                        Task {
                            await profileViewModel.fetchFavorites()
                            await loadAlbumRatings()
                            await homeViewModel.refresh()
                        }
                    }
                )
            }
        }
    }
    
    private func loadAlbumRatings() {
        loadingTask?.cancel()
        loadingTask = Task {
            var ratings: [String: Int] = [:]
            for album in profileViewModel.favoriteAlbums {
                if let rating = await UnifiedReviewService.shared.getRating(for: album) {
                    ratings[album.id.uuidString] = rating
                }
            }
            await MainActor.run {
                self.albumRatings = ratings
            }
        }
    }
}

// Move AlbumSearchRow to top level
struct AlbumSearchRow: View {
    let album: Album
    let isAlreadyFavorited: Bool
    let onAdd: () -> Void

    var body: some View {
        Button(action: {
            if !isAlreadyFavorited {
                onAdd()
            }
        }) {
            HStack {
                CachedAsyncImage(urlString: album.artworkUrl) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color(.systemGray5)
                }
                .frame(width: 40, height: 40)
                .cornerRadius(6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(album.title)
                        .font(.body)
                        .foregroundColor(.primary)
                    if !album.artist.isEmpty {
                        Text(album.artist)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    } else {
                        Text("Unknown Artist")
                            .font(.subheadline)
                            .foregroundColor(.gray)
                            .italic()
                    }
                }
                Spacer()
                if isAlreadyFavorited {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                } else {
                    Image(systemName: "plus.circle.fill")
                        .foregroundColor(.blue)
                }
            }
            .padding(.vertical, 4)
        }
        .disabled(isAlreadyFavorited)
        .opacity(isAlreadyFavorited ? 0.6 : 1.0)
    }
} 