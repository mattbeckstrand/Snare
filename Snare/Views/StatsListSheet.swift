import SwiftUI

// This file referenced SongWithPlays, AlbumWithPlays, and ArtistWithPlays, which no longer exist.
// Commenting out the file content until new stats models are available.
//
// enum StatsListItem: Identifiable { ... }
// struct StatsListSheet: View { ... }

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
                            Text(album.albumDisplay).font(.body)
                            Text(album.artistDisplay).font(.caption).foregroundColor(.gray)
                        }
                        Spacer()
                        Text("\(album.playCount) plays")
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                case .artist(let artist):
                    HStack {
                        Image(systemName: "person.2.fill").foregroundColor(.gray)
                        Text(artist.artistDisplay).font(.body)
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