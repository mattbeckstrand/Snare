import SwiftUI

struct PopularAlbumsGridView: View {
    let albums: [PopularAlbum]
    @Environment(\.dismiss) private var dismiss
    
    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]
    
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(albums) { popularAlbum in
                        NavigationLink(destination: AlbumDetailView(album: popularAlbum.album)) {
                            VStack(alignment: .leading, spacing: 8) {
                                AlbumCoverCard(album: popularAlbum.album)
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(popularAlbum.album.title)
                                        .appTextStyle(.secondary)
                                        .foregroundColor(.primary)
                                        .lineLimit(2)
                                    
                                    Text(popularAlbum.album.artist)
                                        .appTextStyle(.caption)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                    
                                    if popularAlbum.listenCount > 0 {
                                        Text("\(popularAlbum.listenCount) plays")
                                            .appTextStyle(.footnote)
                                            .foregroundColor(.gray)
                                    }
                                }
                            }
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
            }
            .navigationTitle("Popular Albums")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

struct PopularAlbumsGridView_Previews: PreviewProvider {
    static var previews: some View {
        PopularAlbumsGridView(albums: [])
    }
} 