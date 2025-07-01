import SwiftUI

// MARK: - Favorite Albums Section
struct FavoriteAlbumsSection: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @Binding var selectedAlbum: Album?
    @Binding var refreshTrigger: Bool
    @State private var albumRatings: [String: Int] = [:]
    @State private var loadingTask: Task<Void, Never>?
    @State private var albumToDelete: Album?
    @State private var showDeleteConfirmation = false
    @State private var showAllAlbums = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header with See All button
            HStack {
                Text("Albums")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
                
                if !profileViewModel.favoriteAlbums.isEmpty && profileViewModel.favoriteAlbums.count > 6 {
                    Button("See All") {
                        showAllAlbums = true
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.blue)
                }
            }
            .padding(.horizontal, 24)
            
            // Search bar (only when adding new albums)
            if !profileViewModel.albumSearchText.isEmpty || profileViewModel.isSearchingAlbums {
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
            
            // Add album button
            if profileViewModel.albumSearchText.isEmpty && !profileViewModel.isSearchingAlbums {
                Button(action: {
                    profileViewModel.albumSearchText = " " // Trigger search
                }) {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(.blue)
                        Text("Add Album")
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
            if profileViewModel.isSearchingAlbums {
                ProgressView()
                    .padding(.leading, 24)
            } else if !profileViewModel.debouncedAlbumResults.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(profileViewModel.debouncedAlbumResults, id: \.id) { album in
                        let isAlreadyFavorited = profileViewModel.favoriteAlbums.contains(where: { $0.id == album.id })
                        
                        Button(action: { 
                            if !isAlreadyFavorited {
                                selectedAlbum = album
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
                .padding(.horizontal, 24)
            }
            
            // Favorites grid (limited to 6 items)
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
                let displayedAlbums = Array(profileViewModel.favoriteAlbums.prefix(6))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                    ForEach(displayedAlbums, id: \.id) { album in
                        CompactFavoriteAlbumCard(
                            album: album,
                            rating: Binding(
                                get: { albumRatings[album.id.uuidString] ?? 0 },
                                set: { newRating in
                                    albumRatings[album.id.uuidString] = newRating
                                    Task {
                                        await profileViewModel.updateAlbumRating(album, rating: newRating)
                                    }
                                }
                            ),
                            profileViewModel: profileViewModel,
                            onTap: { selectedAlbum = album },
                            onDelete: {
                                albumToDelete = album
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