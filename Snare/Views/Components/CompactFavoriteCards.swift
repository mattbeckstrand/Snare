import SwiftUI

// MARK: - Compact Favorite Song Card
struct CompactFavoriteSongCard: View {
    let song: Song
    @Binding var rating: Double
    let profileViewModel: ProfileViewModel
    let onTap: () -> Void
    let onDelete: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            ZStack {
                // Unified artwork loader with fallback (works even if URL is empty)
                MusicArtworkView(song: song)
                    .aspectRatio(contentMode: .fill)
                
                // Gradient overlay for text readability
                LinearGradient(
                    gradient: Gradient(colors: [Color.clear, Color.black.opacity(0.3)]),
                    startPoint: .center,
                    endPoint: .bottom
                )
                
                // Rating indicator in top right
                if rating > 0 {
                    VStack {
                        HStack {
                            Spacer()
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 8))
                                    .foregroundColor(.yellow)
                                Text("\(Int(round(rating)))")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.black.opacity(0.7)))
                        }
                        Spacer()
                    }
                    .padding(8)
                }
                
                // Song info overlay at bottom - minimal text
                VStack {
                    Spacer()
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                            
                            Text(song.artist)
                                .font(.system(size: 9, weight: .medium))
                                .foregroundColor(.white.opacity(0.9))
                                .lineLimit(1)
                                .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit) // Perfect square like Instagram
        .clipShape(RoundedRectangle(cornerRadius: 2)) // Minimal corner radius like Instagram
        .buttonStyle(PlainButtonStyle())
        .contextMenu {
            Button(role: .destructive, action: onDelete) {
                Label("Remove from Favorites", systemImage: "heart.slash")
            }
        }
    }
}

// MARK: - Compact Favorite Album Card
struct CompactFavoriteAlbumCard: View {
    let album: Album
    @Binding var rating: Double
    let profileViewModel: ProfileViewModel
    let onTap: () -> Void
    let onDelete: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            ZStack {
                // Album art or placeholder - Instagram style square image
                if !album.artworkUrl.isEmpty {
                    CachedAsyncImage(urlString: album.artworkUrl) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Rectangle()
                            .fill(Color.gray.opacity(0.1))
                            .overlay(
                                Image(systemName: "opticaldisc")
                                    .font(.system(size: 20))
                                    .foregroundColor(.gray)
                            )
                    }
                } else {
                    Rectangle()
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: "opticaldisc")
                                .font(.system(size: 20))
                                .foregroundColor(.gray)
                        )
                }
                
                // Gradient overlay for text readability
                LinearGradient(
                    gradient: Gradient(colors: [Color.clear, Color.black.opacity(0.3)]),
                    startPoint: .center,
                    endPoint: .bottom
                )
                
                // Rating indicator in top right
                if rating > 0 {
                    VStack {
                        HStack {
                            Spacer()
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 8))
                                    .foregroundColor(.yellow)
                                Text("\(Int(round(rating)))")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.black.opacity(0.7)))
                        }
                        Spacer()
                    }
                    .padding(8)
                }
                
                // Album info overlay at bottom - minimal text
                VStack {
                    Spacer()
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(album.title)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                            
                            Text(album.artist)
                                .font(.system(size: 9, weight: .medium))
                                .foregroundColor(.white.opacity(0.9))
                                .lineLimit(1)
                                .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit) // Perfect square like Instagram
        .clipShape(RoundedRectangle(cornerRadius: 2)) // Minimal corner radius like Instagram
        .buttonStyle(PlainButtonStyle())
        .contextMenu {
            Button(role: .destructive, action: onDelete) {
                Label("Remove from Favorites", systemImage: "heart.slash")
            }
        }
    }
}

// MARK: - Compact Favorite Artist Card
struct CompactFavoriteArtistCard: View {
    let artistName: String
    @Binding var rating: Double
    let onTap: () -> Void
    let onDelete: () -> Void
    @State private var artworkUrl: String = ""
    
    var body: some View {
        Button(action: onTap) {
            ZStack {
                // Artist artwork or placeholder - Instagram style square
                if !artworkUrl.isEmpty {
                    CachedAsyncImage(urlString: artworkUrl) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Rectangle()
                            .fill(Color.gray.opacity(0.1))
                            .overlay(
                                Image(systemName: "person.2.fill")
                                    .font(.system(size: 20))
                                    .foregroundColor(.gray)
                            )
                    }
                } else {
                    Rectangle()
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: "person.2.fill")
                                .font(.system(size: 20))
                                .foregroundColor(.gray)
                        )
                }
                
                // Gradient overlay for text readability
                LinearGradient(
                    gradient: Gradient(colors: [Color.clear, Color.black.opacity(0.3)]),
                    startPoint: .center,
                    endPoint: .bottom
                )
                
                // Rating indicator in top right
                if rating > 0 {
                    VStack {
                        HStack {
                            Spacer()
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 8))
                                    .foregroundColor(.yellow)
                                Text("\(Int(round(rating)))")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.black.opacity(0.7)))
                        }
                        Spacer()
                    }
                    .padding(8)
                }
                
                // Artist name overlay at bottom - minimal text
                VStack {
                    Spacer()
                    HStack {
                        Text(artistName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit) // Perfect square like Instagram
        .clipShape(RoundedRectangle(cornerRadius: 2)) // Minimal corner radius like Instagram
        .buttonStyle(PlainButtonStyle())
        .contextMenu {
            Button(role: .destructive, action: onDelete) {
                Label("Remove from Favorites", systemImage: "heart.slash")
            }
        }
        .onAppear {
            Task {
                artworkUrl = await ArtistArtworkService.shared.getArtworkUrl(for: artistName)
            }
        }
    }
} 