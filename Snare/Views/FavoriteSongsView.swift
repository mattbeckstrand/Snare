import SwiftUI

struct FavoriteSongsView: View {
    @Binding var favoriteSongs: [Song]
    var onSelect: (Song) -> Void
    
    let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
    
    var body: some View {
        NavigationView {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(favoriteSongs, id: \ .id) { song in
                        Button(action: { onSelect(song) }) {
                            if let url = URL(string: song.albumArtUrl), !song.albumArtUrl.isEmpty {
                                AsyncImage(url: url) { image in
                                    image.resizable().aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Color(.systemGray5)
                                }
                                .frame(width: 100, height: 100)
                                .cornerRadius(12)
                            } else {
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color(.systemGray5))
                                    .frame(width: 100, height: 100)
                                    .overlay(
                                        Image(systemName: "music.note")
                                            .font(.largeTitle)
                                            .foregroundColor(.gray)
                                    )
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Favorite Songs")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
} 