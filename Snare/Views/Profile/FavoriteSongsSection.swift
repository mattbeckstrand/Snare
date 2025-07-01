import SwiftUI

// MARK: - Favorite Songs Section
struct FavoriteSongsSection: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @Binding var selectedSong: Song?
    @Binding var refreshTrigger: Bool
    @State private var songRatings: [UUID: Int] = [:]
    @State private var loadingTask: Task<Void, Never>?
    @State private var songToDelete: Song?
    @State private var showDeleteConfirmation = false
    @State private var showAllSongs = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header with See All button
            HStack {
                Text("Songs")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
                
                if !profileViewModel.favoriteSongs.isEmpty && profileViewModel.favoriteSongs.count > 6 {
                    Button("See All") {
                        showAllSongs = true
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.blue)
                }
            }
            .padding(.horizontal, 24)
            
            // Search bar (only when adding new songs)
            if !profileViewModel.songSearchText.isEmpty || profileViewModel.isSearchingSongs {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.gray)
                        .font(.system(size: 16))
                    TextField("Search for songs...", text: $profileViewModel.songSearchText)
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
            
            // Add song button
            if profileViewModel.songSearchText.isEmpty && !profileViewModel.isSearchingSongs {
                Button(action: {
                    profileViewModel.songSearchText = " " // Trigger search
                }) {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(.blue)
                        Text("Add Song")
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
            
            // Search results
            if profileViewModel.isSearchingSongs {
                ProgressView()
                    .padding(.leading, 24)
            } else if !profileViewModel.debouncedSongResults.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(profileViewModel.debouncedSongResults, id: \.id) { song in
                        let isAlreadyFavorited = profileViewModel.favoriteSongs.contains(where: { $0.id == song.id })
                        
                        Button(action: { 
                            if !isAlreadyFavorited {
                                selectedSong = song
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
            
            // Favorites grid (limited to 6 items)
            if profileViewModel.favoriteSongs.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "music.note")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No favorite songs yet")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    Text("Add songs you love to see them here")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            } else {
                let displayedSongs = Array(profileViewModel.favoriteSongs.prefix(6))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                    ForEach(displayedSongs, id: \.id) { song in
                        CompactFavoriteSongCard(
                            song: song,
                            rating: Binding(
                                get: { songRatings[song.id] ?? 0 },
                                set: { newRating in
                                    songRatings[song.id] = newRating
                                    Task {
                                        await profileViewModel.updateSongRating(song, rating: newRating)
                                    }
                                }
                            ),
                            profileViewModel: profileViewModel,
                            onTap: { selectedSong = song },
                            onDelete: {
                                songToDelete = song
                                showDeleteConfirmation = true
                            }
                        )
                    }
                }
                .padding(.horizontal, 24)
            }
        }
    }
} 