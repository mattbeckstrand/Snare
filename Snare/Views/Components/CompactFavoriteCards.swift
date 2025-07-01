import SwiftUI

// MARK: - Compact Favorite Song Card
struct CompactFavoriteSongCard: View {
    let song: Song
    @Binding var rating: Int
    let profileViewModel: ProfileViewModel
    let onTap: () -> Void
    let onDelete: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                // Album art or placeholder
                ZStack {
                    if !song.albumArtUrl.isEmpty {
                        CachedAsyncImage(urlString: song.albumArtUrl) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.gray.opacity(0.1))
                        }
                    } else {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.gray.opacity(0.1))
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 24))
                                    .foregroundColor(.gray)
                            )
                    }
                    
                    // Rating indicator
                    if rating > 0 {
                        VStack {
                            HStack {
                                Spacer()
                                HStack(spacing: 2) {
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 8))
                                        .foregroundColor(.yellow)
                                    Text("\(rating)")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundColor(.white)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.black.opacity(0.8)))
                            }
                            Spacer()
                        }
                        .padding(6)
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                // Song details
                VStack(spacing: 2) {
                    Text(song.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(song.artist)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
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
    @Binding var rating: Int
    let profileViewModel: ProfileViewModel
    let onTap: () -> Void
    let onDelete: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                // Album art or placeholder
                ZStack {
                    if !album.artworkUrl.isEmpty {
                        CachedAsyncImage(urlString: album.artworkUrl) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.gray.opacity(0.1))
                        }
                    } else {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.gray.opacity(0.1))
                            .overlay(
                                Image(systemName: "opticaldisc")
                                    .font(.system(size: 24))
                                    .foregroundColor(.gray)
                            )
                    }
                    
                    // Rating indicator
                    if rating > 0 {
                        VStack {
                            HStack {
                                Spacer()
                                HStack(spacing: 2) {
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 8))
                                        .foregroundColor(.yellow)
                                    Text("\(rating)")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundColor(.white)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.black.opacity(0.8)))
                            }
                            Spacer()
                        }
                        .padding(6)
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                // Album details
                VStack(spacing: 2) {
                    Text(album.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(album.artist)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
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
    @Binding var rating: Int
    let onTap: () -> Void
    let onDelete: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                // Artist placeholder
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: "person.2.fill")
                                .font(.system(size: 24))
                                .foregroundColor(.gray)
                        )
                    
                    // Rating indicator
                    if rating > 0 {
                        VStack {
                            HStack {
                                Spacer()
                                HStack(spacing: 2) {
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 8))
                                        .foregroundColor(.yellow)
                                    Text("\(rating)")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundColor(.white)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.black.opacity(0.8)))
                            }
                            Spacer()
                        }
                        .padding(6)
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                // Artist name
                Text(artistName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(PlainButtonStyle())
        .contextMenu {
            Button(role: .destructive, action: onDelete) {
                Label("Remove from Favorites", systemImage: "heart.slash")
            }
        }
    }
} 