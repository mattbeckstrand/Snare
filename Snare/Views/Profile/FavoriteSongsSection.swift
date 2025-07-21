import SwiftUI

// MARK: - Favorite Songs Section
struct FavoriteSongsSection: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @Binding var selectedSong: Song?
    @Binding var refreshTrigger: Bool
    @Binding var showSongReviews: Bool
    @Binding var startingSong: Song?
    var homeViewModel: HomeViewModel
    @State private var songRatings: [UUID: Double] = [:]
    @State private var loadingTask: Task<Void, Never>? = nil
    @State private var songToDelete: Song? = nil
    @State private var showDeleteConfirmation = false
    @State private var showReviewModal = false
    @State private var songToReview: Song? = nil
    // Track the last song added from search to make the + button green
    @State private var lastAddedSongId: UUID? = nil
    
    private var searchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.gray)
                .appTextStyle(.body)
            TextField("Search for songs...", text: $profileViewModel.songSearchText)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .appTextStyle(.body)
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
    
    private var searchResults: some View {
        Group {
            if profileViewModel.isSearchingSongs {
                ProgressView()
                    .padding(.leading, 24)
            } else if !profileViewModel.debouncedSongResults.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(profileViewModel.debouncedSongResults, id: \.id) { song in
                        let isAlreadyFavorited = profileViewModel.favoriteSongs.contains(where: { $0.id == song.id })
                        let isJustAdded = lastAddedSongId == song.id
                        Button(action: {
                            if !isAlreadyFavorited {
                                // Update UI state immediately for responsiveness
                                lastAddedSongId = song.id
                                songToReview = song
                                showReviewModal = true
                                // Perform async add in the background
                                Task {
                                    await profileViewModel.addFavoriteSong(song)
                                    await MainActor.run {
                                        profileViewModel.songSearchText = ""
                                        profileViewModel.debouncedSongResults = []
                                        profileViewModel.isSongSearchActive = false
                                    }
                                }
                            }
                        }) {
                            HStack {
                                CachedAsyncImage(urlString: song.albumArtUrl) { image in
                                    image.resizable().aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Color(.systemGray5)
                                }
                                .frame(width: 40, height: 40)
                                .cornerRadius(6)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title)
                                        .font(.body)
                                        .foregroundColor(.primary)
                                    Text(song.artist)
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                                Spacer()
                                if isAlreadyFavorited || isJustAdded {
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
                .padding(.horizontal, 24)
            }
        }
    }
    
    private var favoritesGrid: some View {
        Group {
            if profileViewModel.isLoading {
                // Loading placeholder to prevent layout shifting
                VStack(spacing: 8) {
                    ForEach(0..<6, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(.systemGray5))
                            .frame(width: 100, height: 100)
                            .redacted(reason: .placeholder)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            } else if profileViewModel.favoriteSongs.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "music.note")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No favorite songs yet")
                        .appTextStyle(.body)
                        .foregroundColor(.gray)
                    Text("Add songs you love to see them here")
                        .appTextStyle(.secondary)
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 3), spacing: 1) {
                    ForEach(profileViewModel.favoriteSongs, id: \.id) { song in
                        CompactFavoriteSongCard(
                            song: song,
                            rating: Binding(
                                get: { songRatings[song.id] ?? 0 },
                                set: { newRating in
                                    songRatings[song.id] = newRating
                                    Task {
                                        try? await UnifiedReviewService.shared.updateReview(for: song, review: nil, rating: newRating)
                                    }
                                }
                            ),
                            profileViewModel: profileViewModel,
                            onTap: {
                                startingSong = song
                                showSongReviews = true
                            },
                            onDelete: {
                                songToDelete = song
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
            if profileViewModel.isSongSearchActive || !profileViewModel.songSearchText.isEmpty || profileViewModel.isSearchingSongs {
                searchBar
            }
            searchResults
            favoritesGrid
        }
        .onAppear(perform: loadSongRatings)
        .onChange(of: profileViewModel.favoriteSongs) { _ in loadSongRatings() }
        .onChange(of: songRatings) { _ in }
        .onChange(of: refreshTrigger) { _ in loadSongRatings() }
        .alert(isPresented: $showDeleteConfirmation) {
            Alert(
                title: Text("Remove from Favorites"),
                message: Text("Are you sure you want to remove this song from your favorites?"),
                primaryButton: .destructive(Text("Remove")) {
                    if let song = songToDelete {
                        Task {
                            await profileViewModel.removeFavoriteSong(song)
                            await loadSongRatings()
                        }
                    }
                },
                secondaryButton: .cancel()
            )
        }
        .sheet(isPresented: $showReviewModal, onDismiss: { lastAddedSongId = nil }) {
            if let song = songToReview {
                UnifiedReviewView.create(
                    for: song,
                    isPresented: $showReviewModal,
                    onSuccess: {
                        print("🔄 [FavoriteSongsSection] onSuccess callback triggered")
                        Task {
                            print("🔄 [FavoriteSongsSection] Starting refresh tasks")
                            await profileViewModel.fetchFavorites()
                            await loadSongRatings()
                            await homeViewModel.refresh(force: true)
                            print("✅ [FavoriteSongsSection] Refresh tasks completed")
                        }
                    }
                )
            }
        }
    }
    
    private func loadSongRatings() {
        loadingTask?.cancel()
        loadingTask = Task {
            var ratings: [UUID: Double] = [:]
            for song in profileViewModel.favoriteSongs {
                if let rating = await UnifiedReviewService.shared.getRating(for: song) {
                    ratings[song.id] = rating
                }
            }
            await MainActor.run {
                self.songRatings = ratings
            }
        }
    }
} 