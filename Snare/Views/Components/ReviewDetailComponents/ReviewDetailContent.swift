import SwiftUI

// MARK: - Review Detail Content (extracted from ReviewDetailView)

extension ReviewDetailView {

    // MARK: - Attachments Rendering (Mentions)
    @ViewBuilder
    var attachmentsMentions: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Favorite tracks")
                .font(.system(size: 15, weight: .semibold))
            // Horizontal scroller of compact chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(attachedSongs, id: \.id) { song in
                        NavigationLink(destination: NewSongDetailView(song: song)) {
                            HStack(spacing: 6) {
                                Image(systemName: "music.note")
                                    .font(.system(size: 10, weight: .bold))
                                Text(song.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color(.systemGray6)))
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(.top, 2)
    }

    // MARK: - Post Components
    var postHeader: some View {
        HStack(alignment: .top, spacing: 12) {
            if let profile = profile, let userID = UUID(uuidString: profile.id) {
                Button(action: {
                    selectedProfileForNavigation = userID
                }) {
                    HStack(alignment: .top, spacing: 12) {
                        ProfileAvatar(avatarUrl: profile.avatar_url, size: 48)

                        VStack(alignment: .leading) {
                            Text(profile.displayName ?? "User")
                                .font(.system(size: 17, weight: .semibold))
                            if let username = profile.username {
                                Text("@\(username)")
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                HStack(alignment: .top, spacing: 12) {
                    ProfileAvatar(avatarUrl: profile?.avatar_url, size: 48)

                    VStack(alignment: .leading) {
                        Text(profile?.displayName ?? "User")
                            .font(.system(size: 17, weight: .semibold))
                        if let username = profile?.username {
                            Text("@\(username)")
                                .appTextStyle(.secondary)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            Spacer()
            Button(action: { showActionSheet = true }) {
                Image(systemName: "ellipsis")
                    .foregroundColor(.secondary)
            }
            .padding(.trailing, 4)
        }
    }

    @ViewBuilder
    var postBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Title / Artist / Album information
            VStack(alignment: .leading, spacing: 2) {
                if favorite.itemType == "album" {
                    // Show album title and artist only
                    if let albumTitle = favorite.title, !albumTitle.isEmpty {
                        Text(albumTitle)
                            .font(.system(size: 20, weight: .bold))
                    }
                    if let artist = favorite.artist, !artist.isEmpty {
                        Text(artist)
                            .appTextStyle(.secondary)
                    }
                } else if favorite.itemType == "artist" {
                    // Show only the artist name
                    if let artistName = favorite.artist ?? favorite.title, !artistName.isEmpty {
                        Text(artistName)
                            .font(.system(size: 20, weight: .bold))
                    }
                } else {
                    // Default (song) - show title, artist, and album
                    if let title = favorite.title, !title.isEmpty {
                        Text(title)
                            .font(.system(size: 20, weight: .bold))
                    }
                    if let artist = favorite.artist, !artist.isEmpty {
                        Text(artist)
                            .appTextStyle(.secondary)
                    }
                    if let album = favorite.album, !album.isEmpty {
                        Text(album)
                            .appTextStyle(.secondary)
                    }
                }
            }

            // Artwork image
            artworkView

            // Rating stars or discovery pill
            if isDiscovery {
                ratingRow
            } else if let rating = favorite.rating, rating > 0 {
                ratingRow
            }

            // Review text
            if let reviewText = favorite.review, !reviewText.isEmpty {
                if let t = customReviewTitle {
                    Text(t)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.primary)
                }
                let attributed = AttributedString(markdownPreservingWhitespace: reviewText)
                Text(attributed)
                    .lineSpacing(4)
            }
            // Mentions of attached songs below commentary
            if !attachedSongs.isEmpty {
                attachmentsMentions
            }
        }
    }

    var songInfo: some View {
        HStack(spacing: 12) {
            artworkView
                .frame(width: 80, height: 80)

            VStack(alignment: .leading, spacing: 4) {
                Text(favorite.title ?? "Song Title")
                    .font(.headline)
                Text(favorite.artist ?? "Artist Name")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                if let rating = favorite.rating, rating > 0 {
                    ratingRow
                }
            }
            Spacer()
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    var postMetadata: some View {
        Group {
            if let edited = editedAtDate {
                Button(action: { withAnimation { showOriginalOverlay = true } }) {
                    HStack(spacing: 6) {
                        Text("Last edited " + edited.formatted(date: .omitted, time: .shortened))
                        Text("· " + edited.formatted(date: .numeric, time: .omitted))
                    }
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(previousReviewText == nil)
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
            } else {
                HStack(spacing: 6) {
                    Text(favorite.createdAt.formatted(date: .omitted, time: .shortened))
                    Text("· " + favorite.createdAt.formatted(date: .long, time: .omitted))
                }
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
            }
        }
    }

    @ViewBuilder
    var postContentView: some View {
        headerRow

        if let review = favorite.review, !review.isEmpty {
            Text(review)
                .font(.body)
                .foregroundColor(.primary)
        }

        ratingRow

        artworkView

        Text(favorite.createdAt.formatted(date: .abbreviated, time: .shortened))
            .font(.footnote)
            .foregroundColor(.secondary)

    }

    @ViewBuilder
    var artworkView: some View {
        if favorite.itemType == "song", let song = favorite.toSong() {
            NavigationLink(destination: NewSongDetailView(song: song)) {
                ArtworkView(item: .song(song))
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .clipped()
                    .cornerRadius(8)
                    .overlay(
                        GeometryReader { geo in
                            Color.clear

                        }
                    )
            }
            .buttonStyle(PlainButtonStyle())
        } else if favorite.itemType == "album", let album = favorite.toAlbum() {
            NavigationLink(destination: AlbumDetailView(album: album)) {
                ArtworkView(item: .album(name: album.title, artist: album.artist, url: album.artworkUrl))
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .clipped()
                    .cornerRadius(8)
            }
            .buttonStyle(PlainButtonStyle())
        } else if favorite.itemType == "artist" {
            let artistName = favorite.artist ?? favorite.title ?? favorite.itemId
            NavigationLink(destination: ArtistDetailView(artistName: artistName)) {
                ArtworkView(item: .artist(name: artistName, url: nil))
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .clipped()
                    .cornerRadius(8)
            }
            .buttonStyle(PlainButtonStyle())
        }
    }

    var headerRow: some View {
        HStack(alignment: .top, spacing: 8) {
            Group {
                if let profile = profile, let userID = UUID(uuidString: profile.id) {
                    Button(action: {
                        selectedProfileForNavigation = userID
                    }) {
                        ProfileAvatar(avatarUrl: profile.avatar_url, size: 40)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else if let url = profile?.avatar_url {
                    ProfileAvatar(avatarUrl: url, size: 40)
                }
            }
            VStack(alignment: .leading) {
                Text(profile?.displayName ?? profile?.username ?? "Unknown")
                    .font(.headline)
                if let username = profile?.username {
                    Text("@\(username)")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
        }
    }

    // Moved rating stars display here for immediate context
    @ViewBuilder var ratingRow: some View {
        if isDiscovery {
            Text("DISCOVERY")
                .font(.caption2.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    LinearGradient(colors: [Color.purple, Color.indigo], startPoint: .top, endPoint: .bottom)
                )
                .clipShape(Capsule())
                .padding(.vertical, 4)
        } else if let rating = favorite.rating, rating > 0 {
            HStack(spacing: 2) {
                ForEach(0..<5) { idx in
                    let filled = rating >= Double(idx) + 1
                    let half = !filled && rating >= Double(idx) + 0.5
                    Image(systemName: filled ? "star.fill" : (half ? "star.leadinghalf.filled" : "star"))
                        .foregroundColor(filled || half ? .yellow : .secondary)
                        .appTextStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }
}
