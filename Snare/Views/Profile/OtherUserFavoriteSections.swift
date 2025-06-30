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
                                if let song = convertFavoriteToSong(favorite) {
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
    
    private func convertFavoriteToSong(_ favorite: UserFavorite) -> Song? {
        guard let title = favorite.title,
              let artist = favorite.artist,
              let album = favorite.album else { return nil }
        
        // Extract album art URL from metadata if available
        var albumArtUrl = ""
        if let metadata = favorite.itemMetadata,
           let data = metadata.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let artUrl = json["albumArtUrl"] as? String {
            albumArtUrl = artUrl
        }
        
        return Song(
            id: UUID(),
            title: title,
            artist: artist,
            album: album,
            albumArtUrl: albumArtUrl,
            duration: 0,
            genre: nil,
            releaseDate: nil,
            createdAt: favorite.createdAt,
            spotifyId: nil,
            appleMusicId: nil,
            previewUrl: nil,
            externalUrls: nil,
            playedAt: nil
        )
    }
}

// MARK: - Other User Favorite Albums Section
struct OtherUserFavoriteAlbumsSection: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Binding var selectedAlbum: Album?
    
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
                                if let album = convertFavoriteToAlbum(favorite) {
                                    selectedAlbum = album
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal, 24)
            }
        }
    }
    
    private func convertFavoriteToAlbum(_ favorite: UserFavorite) -> Album? {
        guard let title = favorite.title,
              let artist = favorite.artist else { return nil }
        
        // Extract artwork URL from metadata if available
        var artworkUrl = ""
        if let metadata = favorite.itemMetadata,
           let data = metadata.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let artUrl = json["artworkUrl"] as? String {
            artworkUrl = artUrl
        }
        
        return Album(
            id: UUID(),
            title: title,
            artist: artist,
            artworkUrl: artworkUrl,
            releaseDate: nil,
            totalTracks: nil,
            genres: nil,
            createdAt: favorite.createdAt,
            appleMusicId: nil,
            spotifyId: nil,
            previewUrl: nil,
            externalUrls: nil
        )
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
                    
                    if let metadata = favorite.itemMetadata,
                       let data = metadata.data(using: .utf8),
                       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let artUrl = json["albumArtUrl"] as? String,
                       !artUrl.isEmpty {
                        AsyncImage(url: URL(string: artUrl)) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            Image(systemName: "music.note")
                                .font(.system(size: 24))
                                .foregroundColor(.gray)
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
                    
                    if let metadata = favorite.itemMetadata,
                       let data = metadata.data(using: .utf8),
                       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let artUrl = json["artworkUrl"] as? String,
                       !artUrl.isEmpty {
                        AsyncImage(url: URL(string: artUrl)) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            Image(systemName: "square.stack")
                                .font(.system(size: 24))
                                .foregroundColor(.gray)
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
                // Artist placeholder
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.1))
                        .aspectRatio(1, contentMode: .fit)
                    
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 24))
                        .foregroundColor(.gray)
                    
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