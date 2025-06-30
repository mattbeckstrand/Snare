import SwiftUI

struct FavoriteAlbumsView: View {
    @Binding var favoriteAlbums: [Album]
    @Binding var ratings: [String: Int]
    let profileViewModel: ProfileViewModel
    var onSelect: (Album) -> Void
    var onDelete: ((Album) -> Void)?
    var onUpdate: (() -> Void)?
    
    let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(favoriteAlbums, id: \.id) { album in
                        VStack(spacing: 8) {
                            Button(action: { onSelect(album) }) {
                                AsyncImage(url: URL(string: album.artworkUrl)) { image in
                                    image.resizable().aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Color(.systemGray5)
                                        .overlay(
                                            Image(systemName: "opticaldisc")
                                                .font(.largeTitle)
                                                .foregroundColor(.gray)
                                        )
                                }
                                .frame(width: 110, height: 110)
                                .cornerRadius(12)
                            }
                            
                            VStack(spacing: 4) {
                                Text(album.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.black)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                
                                Text(album.artist)
                                    .font(.system(size: 12))
                                    .foregroundColor(.gray)
                                    .lineLimit(1)
                                
                                // Rating stars
                                let rating = ratings[album.id.uuidString] ?? 0
                                if rating > 0 {
                                    HStack(spacing: 2) {
                                        ForEach(1...5, id: \.self) { star in
                                            Image(systemName: star <= rating ? "star.fill" : "star")
                                                .font(.system(size: 12))
                                                .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.3))
                                        }
                                    }
                                }
                            }
                        }
                        .contextMenu {
                            if let onDelete = onDelete {
                                Button(role: .destructive, action: { onDelete(album) }) {
                                    Label("Remove from Favorites", systemImage: "heart.slash")
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Favorite Albums")
            .navigationBarTitleDisplayMode(.inline)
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