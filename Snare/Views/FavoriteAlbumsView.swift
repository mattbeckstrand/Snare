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
    @State private var albumToDelete: Album?
    @State private var showDeleteAlert = false
    
    var body: some View {
        NavigationView {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(favoriteAlbums, id: \.id) { album in
                        VStack(spacing: 8) {
                            Button(action: { onSelect(album) }) {
                                CachedAsyncImage(urlString: album.artworkUrl) { image in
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
                        .onLongPressGesture {
                            // Long press to delete
                            if onDelete != nil {
                                albumToDelete = album
                                showDeleteAlert = true
                            }
                        }
                        .contextMenu {
                            if let onDelete = onDelete {
                                Button(role: .destructive, action: { 
                                    albumToDelete = album
                                    showDeleteAlert = true
                                }) {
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
            .alert(isPresented: $showDeleteAlert) {
                Alert(
                    title: Text("Remove from Favorites"),
                    message: Text("Are you sure you want to remove \"\(albumToDelete?.title ?? "this album")\" from your favorites?"),
                    primaryButton: .destructive(Text("Remove")) {
                        if let album = albumToDelete, let onDelete = onDelete {
                            onDelete(album)
                        }
                        albumToDelete = nil
                    },
                    secondaryButton: .cancel {
                        albumToDelete = nil
                    }
                )
            }
        }
    }
} 