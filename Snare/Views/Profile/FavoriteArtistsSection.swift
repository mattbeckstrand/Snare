import SwiftUI

// MARK: - Favorite Artists Section
struct FavoriteArtistsSection: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @Binding var selectedArtist: String?
    @Binding var refreshTrigger: Bool
    @Binding var showArtistReviews: Bool
    @Binding var startingArtist: String?
    var homeViewModel: HomeViewModel
    @State private var artistRatings: [String: Double] = [:]
    @State private var loadingTask: Task<Void, Never>? = nil
    @State private var artistToDelete: String? = nil
    @State private var showDeleteConfirmation = false
    @State private var showAllArtists = false
    @State private var showReviewModal = false
    @State private var artistToReview: String? = nil
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if profileViewModel.isArtistSearchActive || !profileViewModel.artistSearchText.isEmpty || profileViewModel.isSearchingArtists {
                searchBar
            }
            searchResults
            favoritesGrid
        }
        .sheet(isPresented: $showAllArtists) {
            FavoriteArtistsView(
                favoriteArtists: $profileViewModel.favoriteArtists,
                ratings: $artistRatings,
                profileViewModel: profileViewModel,
                onSelect: { artist in selectedArtist = artist },
                onDelete: { artist in
                    artistToDelete = artist
                    showDeleteConfirmation = true
                },
                onUpdate: {
                    Task {
                        await profileViewModel.fetchFavorites()
                        await loadArtistRatings()
                        await homeViewModel.refresh(force: true)
                    }
                }
            )
        }
        .onAppear(perform: loadArtistRatings)
        .onChange(of: profileViewModel.favoriteArtists) { _ in loadArtistRatings() }
        .onChange(of: artistRatings) { _ in }
        .onChange(of: refreshTrigger) { _ in loadArtistRatings() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in loadArtistRatings() }
        .onDisappear { loadingTask?.cancel() }
        .confirmationDialog(
            "Remove from Favorites",
            isPresented: $showDeleteConfirmation,
            presenting: artistToDelete
        ) { artist in
            Button("Remove", role: .destructive) {
                Task {
                    await profileViewModel.removeFavoriteArtist(artist)
                    artistToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) {
                artistToDelete = nil
            }
        } message: { artist in
            Text("Are you sure you want to remove \"\(artist)\" from your favorites?")
        }
        .fullScreenCover(isPresented: $showReviewModal) {
            if let artist = artistToReview {
                UnifiedReviewView.create(
                    for: artist,
                    isPresented: $showReviewModal,
                    onSuccess: {
                        Task {
                            await profileViewModel.fetchFavorites()
                            await loadArtistRatings()
                            await homeViewModel.refresh(force: true)
                        }
                    }
                )
            }
        }
    }
    
    private var searchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .appForeground(AppColors.secondary)
                .appTextStyle(.body)
            TextField("Search for artists...", text: $profileViewModel.artistSearchText)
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
            if profileViewModel.isSearchingArtists {
                ProgressView()
                    .padding(.leading, 24)
            } else if !profileViewModel.debouncedArtistResults.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(profileViewModel.debouncedArtistResults, id: \.self) { artist in
                        let isAlreadyFavorited = profileViewModel.favoriteArtists.contains(artist)
                        Button(action: {
                            if !isAlreadyFavorited {
                                Task {
                                    await profileViewModel.addFavoriteArtist(artist)
                                    profileViewModel.artistSearchText = ""
                                    profileViewModel.debouncedArtistResults = []
                                    profileViewModel.isArtistSearchActive = false
                                    artistToReview = artist
                                    showReviewModal = true
                                    await profileViewModel.fetchFavorites()
                                    await loadArtistRatings()
                                    await homeViewModel.refresh(force: true)
                                }
                            }
                        }) {
                            HStack {
                                Image(systemName: "person.fill")
                                    .foregroundColor(.gray)
                                    .frame(width: 40, height: 40)
                                    .background(Color(.systemGray5))
                                    .clipShape(Circle())
                                Text(artist)
                                    .appTextStyle(.body)
                                    .appForeground(AppColors.primary)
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
            } else if profileViewModel.favoriteArtists.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No favorite artists yet")
                        .appTextStyle(.body)
                        .foregroundColor(.gray)
                    Text("Add artists you love to see them here")
                        .appTextStyle(.secondary)
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 3), spacing: 1) {
                    ForEach(profileViewModel.favoriteArtists, id: \.self) { artist in
                        CompactFavoriteArtistCard(
                            artistName: artist,
                            rating: Binding(
                                get: { artistRatings[artist] ?? 0 },
                                set: { newRating in
                                    artistRatings[artist] = newRating
                                    Task {
                                        try? await UnifiedReviewService.shared.updateReview(for: artist, review: nil, rating: newRating)
                                    }
                                }
                            ),
                            onTap: {
                                startingArtist = artist
                                showArtistReviews = true
                            },
                            onDelete: {
                                artistToDelete = artist
                                showDeleteConfirmation = true
                            }
                        )
                    }
                }
            }
        }
    }
    
    private func addArtistToFavorites(_ artist: String) {
        // Check if artist is already in favorites
        guard !profileViewModel.favoriteArtists.contains(artist) else {
            return
        }
        
        Task {
            await profileViewModel.addFavoriteArtist(artist)
        }
        profileViewModel.artistSearchText = ""
        profileViewModel.debouncedArtistResults = []
        profileViewModel.isArtistSearchActive = false
    }
    
    private func loadArtistRatings() {
        loadingTask?.cancel()
        loadingTask = Task {
            var ratings: [String: Double] = [:]
            for artist in profileViewModel.favoriteArtists {
                if Task.isCancelled { return }
                do {
                    if let rating = await UnifiedReviewService.shared.getRating(for: artist) {
                        ratings[artist] = rating
                    }
                } catch {
                    continue
                }
            }
            if !Task.isCancelled {
                await MainActor.run {
                    self.artistRatings = ratings
                }
            }
        }
    }
} 