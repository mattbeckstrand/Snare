import SwiftUI

struct TopSongRowView: View {
    let song: Song
    let listenCount: Int
    let rank: Int

    var body: some View {
        HStack(spacing: 8) {
            // Rank indicator
            Text("\(rank)")
                .appTextStyle(.secondary)
                .foregroundColor(.primary)
                .frame(width: 22, alignment: .leading)

            // Album artwork
            ArtworkView(item: .song(song))
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 6))

            // Song details
            VStack(alignment: .leading, spacing: 1) {
                Text(song.title)
                    .appTextStyle(.secondary)
                    .foregroundColor(.primary)
                    .lineLimit(1)

                Text(song.artist)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            // Listen count
            HStack(spacing: 3) {
                Image(systemName: "headphones")
                    .appTextStyle(.caption)
                    .foregroundColor(.gray)
                Text("\(listenCount)")
                    .appTextStyle(.caption)
                    .foregroundColor(.gray)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

struct TopSongRowView_Previews: PreviewProvider {
    static var previews: some View {
        let dummySong = Song(id: UUID(), title: "Sample Song", artist: "Sample Artist", album: "Album", albumArtUrl: "", duration: 200, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil, about: nil)
        TopSongRowView(song: dummySong, listenCount: 1234, rank: 1)
            .previewLayout(.sizeThatFits)
            .padding()
    }
} 