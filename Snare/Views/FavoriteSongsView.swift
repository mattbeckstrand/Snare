import SwiftUI

struct FavoriteSongsView: View {
    @Binding var favoriteSongs: [Song]
    @Binding var ratings: [UUID: Int]
    let profileViewModel: ProfileViewModel
    var onSelect: (Song) -> Void
    var onDelete: ((Song) -> Void)?
    var onUpdate: (() -> Void)?
    
    let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(favoriteSongs, id: \ .id) { song in
                        Button(action: { onSelect(song) }) {
                            if !song.albumArtUrl.isEmpty {
                                CachedAsyncImage(urlString: song.albumArtUrl) { image in
                                    image.resizable().aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Color(.systemGray5)
                                        .overlay(
                                            Image(systemName: "music.note")
                                                .font(.largeTitle)
                                                .foregroundColor(.gray)
                                        )
                                }
                                .frame(width: 110, height: 110)
                                .cornerRadius(12)
                            }
                            
                            VStack(spacing: 4) {
                                Text(song.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.black)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                
                                Text(song.artist)
                                    .font(.system(size: 12))
                                    .foregroundColor(.gray)
                                    .lineLimit(1)
                                
                                // Rating stars
                                let rating = ratings[song.id] ?? 0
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
                                Button(role: .destructive, action: { onDelete(song) }) {
                                    Label("Remove from Favorites", systemImage: "heart.slash")
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Favorite Songs")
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