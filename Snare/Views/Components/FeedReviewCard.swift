import SwiftUI

/// A lightweight review card optimised for feed usage.
/// Emphasises the media artwork and title; user avatar is a small overlay.
struct FeedReviewCard: View {
    let favorite: UserFavorite
    let profile: Profile?
    var onUserTapped: (() -> Void)? = nil
    var onCardTapped: (() -> Void)? = nil

    // Extract title/artist and artwork
    private var title: String {
        favorite.title ?? "Unknown"
    }
    private var subtitle: String {
        favorite.artist ?? ""
    }
    private var artworkURL: String {
        if favorite.itemType == "song", let song = favorite.toSong() {
            return song.albumArtUrl
        }
        if favorite.itemType == "album", let album = favorite.toAlbum() {
            return album.artworkUrl
        }
        if favorite.itemType == "artist" {
            // Try metadata
            if let meta = favorite.itemMetadata,
               let data = meta.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let art = json["artistArtUrl"] as? String {
                return art
            }
        }
        // fallback empty
        return ""
    }

    var body: some View {
        Button(action: { onCardTapped?() }) {
            HStack(spacing: 12) {
                // Artwork
                ZStack(alignment: .bottomTrailing) {
                    if !artworkURL.isEmpty {
                        CachedAsyncImage(urlString: artworkURL) { img in
                            img.resizable().aspectRatio(contentMode: .fill)
                        } placeholder: {
                            Color(.secondarySystemBackground)
                                .onAppear {
                                    #if DEBUG
                                    print("🖼️ Placeholder image shown for title: \(title), URL: \(artworkURL)")
                                    #endif
                                }
                        }
                    } else {
                        Color(.secondarySystemBackground)
                            .onAppear {
                                #if DEBUG
                                print("🖼️ No artwork URL for title: \(title)")
                                #endif
                            }
                    }
                    // tiny avatar overlay on artwork corner
                    if let url = profile?.avatar_url {
                        Button(action: { onUserTapped?() }) {
                            ProfileAvatar(avatarUrl: url, size: 24)
                                .overlay(Circle().stroke(Color.white, lineWidth: 2))
                        }
                        .buttonStyle(PlainButtonStyle())
                        .offset(x: -4, y: -4)
                    }
                }
                .frame(width: 120, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                // Details column
                VStack(alignment: .leading, spacing: 6) {
                    // Title & Artist
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 16, weight: .semibold))
                            .lineLimit(1)
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }

                    // Review snippet if available
                    if let snippet = reviewSnippet {
                        Text("\"" + snippet + "\"")
                            .font(.system(size: 13))
                            .foregroundColor(.primary)
                            .lineLimit(3)
                    }

                    // Rating stars row
                    if let rating = favorite.rating, rating > 0 {
                        HStack(spacing: 2) {
                            ForEach(0..<5) { idx in
                                let filled = rating >= Double(idx)+1
                                let half = !filled && rating >= Double(idx)+0.5
                                Image(systemName: filled ? "star.fill" : (half ? "star.leadinghalf.filled" : "star"))
                                    .font(.system(size: 12))
                                    .foregroundColor(filled || half ? .yellow : .secondary)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .background(Color(.systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Color.black.opacity(0.08), radius: 6, x: 0, y: 4)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var reviewSnippet: String? {
        guard let text = favorite.review, !text.isEmpty else { return nil }
        // return first 80 chars
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 80 { return trimmed }
        return String(trimmed.prefix(77)) + "…"
    }
}

// Preview
#if DEBUG
struct FeedReviewCard_Previews: PreviewProvider {
    static var previews: some View {
        let mockSong = Song(id: UUID(), title: "Song Title", artist: "Artist", album: "Album", albumArtUrl: "", duration: 0, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil)
        let mockFav = UserFavorite(
            id: UUID().uuidString,
            userId: UUID().uuidString,
            itemType: "song",
            itemId: mockSong.id.uuidString,
            displayOrder: 0,
            createdAt: Date(),
            itemMetadata: nil,
            title: mockSong.title,
            artist: mockSong.artist,
            album: mockSong.album,
            review: nil,
            rating: nil,
            user: nil,
            song: mockSong
        )
        FeedReviewCard(favorite: mockFav, profile: nil)
            .previewLayout(.sizeThatFits)
    }
}
#endif 