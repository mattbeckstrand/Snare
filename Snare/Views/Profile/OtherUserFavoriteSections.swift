import SwiftUI

// MARK: - Other User Favorite Songs Section
struct OtherUserFavoriteSongsSection: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var selectedSong: Song?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Text("Songs")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                Spacer()
            }
            .padding(.horizontal, 24)
            
            // Favorites grid
            if viewModel.favoriteSongs.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "music.note")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No favorite songs yet")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    Text("This user hasn't favorited any songs yet")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                    ForEach(viewModel.favoriteSongs, id: \.id) { favorite in
                        OtherUserSongCard(
                            favorite: favorite,
                            onTap: {
                                if let song = favorite.toSong() {
                                    selectedSong = song
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal, 24)
            }
        }
    }

}

// MARK: - Other User Favorite Albums Section
struct OtherUserFavoriteAlbumsSection: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var selectedAlbum: Album?
    @Binding var showAlbumReviews: Bool
    @Binding var startingAlbum: Album?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Text("Albums")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                Spacer()
            }
            .padding(.horizontal, 24)
            
            // Favorites grid
            if viewModel.favoriteAlbums.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "square.stack")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No favorite albums yet")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    Text("This user hasn't favorited any albums yet")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                    ForEach(viewModel.favoriteAlbums, id: \.id) { favorite in
                        OtherUserAlbumCard(
                            favorite: favorite,
                            onTap: {
                                if let album = favorite.toAlbum() {
                                    startingAlbum = album
                                    showAlbumReviews = true
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal, 24)
            }
        }
    }

}

// MARK: - Other User Favorite Artists Section
struct OtherUserFavoriteArtistsSection: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var selectedArtist: IdentifiableString?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Text("Artists")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                Spacer()
            }
            .padding(.horizontal, 24)
            
            // Favorites grid
            if viewModel.favoriteArtists.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No favorite artists yet")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    Text("This user hasn't favorited any artists yet")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                    ForEach(viewModel.favoriteArtists, id: \.id) { favorite in
                        OtherUserArtistCard(
                            favorite: favorite,
                            onTap: {
                                if let artistName = favorite.title {
                                    selectedArtist = IdentifiableString(artistName)
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal, 24)
            }
        }
    }
}

// MARK: - Card Components

struct OtherUserSongCard: View {
    let favorite: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                // Album art or placeholder
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.1))
                        .aspectRatio(1, contentMode: .fit)
                    let artUrl: String? = {
                        if let metadata = favorite.itemMetadata,
                           let data = metadata.data(using: .utf8),
                           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                           let artUrl = json["albumArtUrl"] as? String, !artUrl.isEmpty {
                            return artUrl
                        }
                        return nil
                    }()
                    if let urlString = artUrl, let url = URL(string: urlString), !urlString.isEmpty {
                        AsyncImage(url: url) { phase in
                            if let image = phase.image {
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } else {
                                Image(systemName: "music.note")
                                    .font(.system(size: 24))
                                    .foregroundColor(.gray)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    } else {
                        Image(systemName: "music.note")
                            .font(.system(size: 24))
                            .foregroundColor(.gray)
                    }
                    
                    // Review indicator
                    if favorite.review != nil || favorite.rating != nil {
                        VStack {
                            HStack {
                                Spacer()
                                HStack(spacing: 4) {
                                    Image(systemName: "text.bubble.fill")
                                        .font(.system(size: 8))
                                        .foregroundColor(.white)
                                    Text("REVIEW")
                                        .font(.system(size: 6, weight: .bold))
                                        .foregroundColor(.white)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.blue))
                            }
                            Spacer()
                        }
                        .padding(6)
                    }
                }
                
                // Song info
                VStack(spacing: 2) {
                    Text(favorite.title ?? "Unknown Song")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(favorite.artist ?? "Unknown Artist")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct OtherUserAlbumCard: View {
    let favorite: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                // Album art or placeholder
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.1))
                        .aspectRatio(1, contentMode: .fit)
                    let artUrl: String? = {
                        if let metadata = favorite.itemMetadata,
                           let data = metadata.data(using: .utf8),
                           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                           let artUrl = json["artworkUrl"] as? String, !artUrl.isEmpty {
                            return artUrl
                        }
                        return nil
                    }()
                    if let urlString = artUrl, let url = URL(string: urlString), !urlString.isEmpty {
                        AsyncImage(url: url) { phase in
                            if let image = phase.image {
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } else {
                                Image(systemName: "square.stack")
                                    .font(.system(size: 24))
                                    .foregroundColor(.gray)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    } else {
                        Image(systemName: "square.stack")
                            .font(.system(size: 24))
                            .foregroundColor(.gray)
                    }
                    
                    // Review indicator
                    if favorite.review != nil || favorite.rating != nil {
                        VStack {
                            HStack {
                                Spacer()
                                HStack(spacing: 4) {
                                    Image(systemName: "text.bubble.fill")
                                        .font(.system(size: 8))
                                        .foregroundColor(.white)
                                    Text("REVIEW")
                                        .font(.system(size: 6, weight: .bold))
                                        .foregroundColor(.white)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.blue))
                            }
                            Spacer()
                        }
                        .padding(6)
                    }
                }
                
                // Album info
                VStack(spacing: 2) {
                    Text(favorite.title ?? "Unknown Album")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(favorite.artist ?? "Unknown Artist")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct OtherUserArtistCard: View {
    let favorite: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                // Artist artwork or placeholder
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.1))
                        .aspectRatio(1, contentMode: .fit)
                    let artUrl: String? = {
                        if let metadata = favorite.itemMetadata,
                           let data = metadata.data(using: .utf8),
                           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                           let artUrl = json["artistArtUrl"] as? String, !artUrl.isEmpty {
                            return artUrl
                        }
                        return nil
                    }()
                    
                    ArtistArtworkView(
                        artistName: favorite.title ?? favorite.artist ?? "Unknown Artist",
                        artworkUrl: artUrl
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    // Review indicator
                    if favorite.review != nil || favorite.rating != nil {
                        VStack {
                            HStack {
                                Spacer()
                                HStack(spacing: 4) {
                                    Image(systemName: "text.bubble.fill")
                                        .font(.system(size: 8))
                                        .foregroundColor(.white)
                                    Text("REVIEW")
                                        .font(.system(size: 6, weight: .bold))
                                        .foregroundColor(.white)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.blue))
                            }
                            Spacer()
                        }
                        .padding(6)
                    }
                }
                // Artist name
                Text(favorite.title ?? "Unknown Artist")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
} 