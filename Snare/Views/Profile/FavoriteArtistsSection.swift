import SwiftUI

// MARK: - Favorite Artists Section
struct FavoriteArtistsSection: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @Binding var selectedArtist: IdentifiableString?
    @Binding var refreshTrigger: Bool
    @State private var artistRatings: [String: Int] = [:]
    @State private var loadingTask: Task<Void, Never>?
    @State private var artistToDelete: String?
    @State private var showDeleteConfirmation = false
    @State private var showAllArtists = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerView
            
            if !profileViewModel.artistSearchText.isEmpty || profileViewModel.isSearchingArtists {
                searchBar
            }
            
            if profileViewModel.artistSearchText.isEmpty && !profileViewModel.isSearchingArtists {
                addArtistButton
            }
            
            searchResults
            
            favoritesGrid
        }
        .sheet(isPresented: $showAllArtists) {
            FavoriteArtistsView(favoriteArtists: $profileViewModel.favoriteArtists,
                               ratings: $artistRatings,
                               profileViewModel: profileViewModel,
                               onSelect: { artist in selectedArtist = IdentifiableString(artist) },
                               onDelete: { artist in
                                 artistToDelete = artist
                                 showDeleteConfirmation = true
                               },
                               onUpdate: {
                                   Task {
                                       await profileViewModel.fetchFavorites()
                                   }
                               })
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
    }
    
    private var headerView: some View {
        HStack {
            Text("Artists")
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundColor(.black)
            
            Spacer()
            
            if !profileViewModel.favoriteArtists.isEmpty && profileViewModel.favoriteArtists.count > 6 {
                Button("See All") {
                    showAllArtists = true
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.blue)
            }
        }
        .padding(.horizontal, 24)
    }
    
    private var searchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.gray)
                .font(.system(size: 16))
            TextField("Search for artists...", text: $profileViewModel.artistSearchText)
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
    
    private var addArtistButton: some View {
        Button(action: {
            profileViewModel.artistSearchText = " " // Trigger search
        }) {
            HStack {
                Image(systemName: "plus.circle.fill")
                    .foregroundColor(.blue)
                Text("Add Artist")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.blue)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Color.blue.opacity(0.1))
            .cornerRadius(8)
        }
        .padding(.horizontal, 24)
    }
    
    @ViewBuilder
    private var searchResults: some View {
        if profileViewModel.isSearchingArtists {
            ProgressView()
                .padding(.leading, 24)
        } else if !profileViewModel.debouncedArtistResults.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(profileViewModel.debouncedArtistResults, id: \.self) { artist in
                    let isAlreadyFavorited = profileViewModel.favoriteArtists.contains(artist)
                    
                    Button(action: {
                        if !isAlreadyFavorited {
                            selectedArtist = IdentifiableString(artist)
                        }
                    }) {
                        HStack {
                            Image(systemName: "person.fill")
                                .foregroundColor(.gray)
                                .frame(width: 40, height: 40)
                                .background(Color(.systemGray5))
                                .clipShape(Circle())
                            
                            Text(artist)
                                .font(.body)
                                .foregroundColor(.primary)
                            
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
            .padding(.horizontal, 24)
        }
    }
    
    @ViewBuilder
    private var favoritesGrid: some View {
        if profileViewModel.favoriteArtists.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "person.3.fill")
                    .font(.system(size: 32))
                    .foregroundColor(.gray.opacity(0.5))
                Text("No favorite artists yet")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
                Text("Add artists you love to see them here")
                    .font(.system(size: 14, design: .rounded))
                    .foregroundColor(.gray.opacity(0.7))
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 32)
        } else {
            let displayedArtists = Array(profileViewModel.favoriteArtists.prefix(6))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                ForEach(displayedArtists, id: \.self) { artist in
                    CompactFavoriteArtistCard(
                        artistName: artist,
                        rating: Binding(
                            get: { artistRatings[artist] ?? 0 },
                            set: { newRating in
                                artistRatings[artist] = newRating
                                Task {
                                    await profileViewModel.updateArtistRating(artist, rating: newRating)
                                }
                            }
                        ),
                        onTap: { selectedArtist = IdentifiableString(artist) },
                        onDelete: {
                            artistToDelete = artist
                            showDeleteConfirmation = true
                        }
                    )
                }
            }
            .padding(.horizontal, 24)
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
    }
    
    private func loadArtistRatings() {
        // Cancel any existing loading task
        loadingTask?.cancel()
        
        loadingTask = Task {
            var ratings: [String: Int] = [:]
            
            for artist in profileViewModel.favoriteArtists {
                // Check if task was cancelled
                if Task.isCancelled { return }
                
                do {
                    if let rating = try await profileViewModel.getArtistRating(artist) {
                        ratings[artist] = rating
                    }
                } catch {
                    // Handle error silently, continue with other artists
                    continue
                }
            }
            
            // Only update if task wasn't cancelled
            if !Task.isCancelled {
                await MainActor.run {
                    self.artistRatings = ratings
                }
            }
        }
    }
} 