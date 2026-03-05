import SwiftUI
import Kingfisher

struct FavoriteAlbumsView: View {
    @Binding var favoriteAlbums: [Album]
    @Binding var ratings: [String: Double]
    let profileViewModel: ProfileViewModel
    var onSelect: (Album) -> Void
    var onDelete: ((Album) -> Void)?
    var onUpdate: (() -> Void)?
    
    let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
    @Environment(\.dismiss) private var dismiss
    @State private var albumToDelete: Album?
    @State private var showDeleteAlert = false
    
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(favoriteAlbums, id: \.id) { album in
                        VStack(spacing: 8) {
                            Button(action: { onSelect(album) }) {
                                                                KFImage(URL(string: album.artworkUrl))
                                    .placeholder {
                                        Color(.systemGray5)
                                            .overlay(
                                                Image(systemName: "opticaldisc")
                                                    .font(.largeTitle)
                                                    .foregroundColor(.gray)
                                        )
                                    }
                                    .fade(duration: 0.25)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                .frame(width: 110, height: 110)
                                .cornerRadius(12)
                            }
                            
                            VStack(spacing: 4) {
                                Text(album.title)
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.black)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                
                                Text(album.artist)
                                    .appTextStyle(.caption)
                                    .foregroundColor(.gray)
                                    .lineLimit(1)
                                
                                // Rating stars
                                let rating = ratings[album.id.uuidString] ?? 0.0
                                if rating > 0 {
                                    HStack(spacing: 2) {
                                        ForEach(0..<5, id: \.self) { idx in
                                            let lower = Double(idx)
                                            let symbol: String = {
                                                if rating >= lower + 1.0 {
                                                    return "star.fill"
                                                } else if rating >= lower + 0.5 {
                                                    return "star.leadinghalf.filled"
                                                } else {
                                                    return "star"
                                                }
                                            }()
                                            Image(systemName: symbol)
                                                .appTextStyle(.caption)
                                                .foregroundColor(symbol == "star" ? .gray.opacity(0.3) : .yellow)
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