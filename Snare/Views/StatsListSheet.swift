import SwiftUI

// Shared enum for list items in stats sheets
enum StatsListItem: Identifiable {
    case song(SongWithPlays)
    case album(AlbumWithPlays)
    case artist(ArtistWithPlays)
    var id: String {
        switch self {
        case .song(let s): return s.id.uuidString
        case .album(let a): return a.id.uuidString
        case .artist(let a): return a.id.uuidString
        }
    }
}

// Shared sheet view for displaying stats
struct StatsListSheet: View {
    let title: String
    let items: [StatsListItem]
    init(title: String, items: [StatsListItem]) {
        self.title = title
        self.items = items
    }
    var body: some View {
        NavigationView {
            List(items) { item in
                switch item {
                case .song(let song):
                    HStack {
                        if let url = URL(string: song.albumArtUrl), !song.albumArtUrl.isEmpty {
                            AsyncImage(url: url) { image in
                                image.resizable().aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Color(.systemGray5)
                            }
                            .frame(width: 44, height: 44)
                            .cornerRadius(8)
                        }
                        VStack(alignment: .leading) {
                            Text(song.title).font(.body)
                            Text(song.artist).font(.caption).foregroundColor(.gray)
                        }
                        Spacer()
                        Text("\(song.playCount) plays")
                            .font(.caption)
                            .foregroundColor(.purple)
                    }
                case .album(let album):
                    HStack {
                        if let url = URL(string: album.artworkUrl), !album.artworkUrl.isEmpty {
                            AsyncImage(url: url) { image in
                                image.resizable().aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Color(.systemGray5)
                            }
                            .frame(width: 44, height: 44)
                            .cornerRadius(8)
                        }
                        VStack(alignment: .leading) {
                            Text(album.title).font(.body)
                            Text(album.artist).font(.caption).foregroundColor(.gray)
                        }
                        Spacer()
                        Text("\(album.playCount) plays")
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                case .artist(let artist):
                    HStack {
                        Image(systemName: "person.2.fill").foregroundColor(.gray)
                        Text(artist.name).font(.body)
                        Spacer()
                        Text("\(artist.playCount) plays")
                            .font(.caption)
                            .foregroundColor(.green)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
} 