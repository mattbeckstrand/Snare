import SwiftUI

struct FavoriteSongsView: View {
    @Binding var favoriteSongs: [Song]
    @Binding var ratings: [UUID: Double]
    let profileViewModel: ProfileViewModel
    var onSelect: (Song) -> Void
    var onDelete: ((Song) -> Void)?
    var onUpdate: (() -> Void)?
    
    let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
    @Environment(\.dismiss) private var dismiss
    @State private var songToDelete: Song?
    @State private var showDeleteAlert = false
    
    var body: some View {
        NavigationView {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(favoriteSongs, id: \.id) { song in
                        Button(action: { onSelect(song) }) {
                            VStack(spacing: 8) {
                                ArtworkView(item: .song(song))
                                    .frame(width: 110, height: 110)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                
                                VStack(spacing: 4) {
                                    Text(song.title)
                                        .appTextStyle(.secondary)
                                        .appForeground(AppColors.primary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.center)
                                    
                                    Text(song.artist)
                                        .appTextStyle(.caption)
                                        .appForeground(AppColors.secondary)
                                        .lineLimit(1)
                                    
                                    // Rating stars
                                    let rating = ratings[song.id] ?? 0.0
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
                        }
                        .onLongPressGesture {
                            // Long press to delete
                            if onDelete != nil {
                                songToDelete = song
                                showDeleteAlert = true
                            }
                        }
                        .contextMenu {
                            if let onDelete = onDelete {
                                Button(role: .destructive, action: { 
                                    songToDelete = song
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
            .navigationTitle("Favorite Songs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .swipeToGoBack()
            .alert(isPresented: $showDeleteAlert) {
                Alert(
                    title: Text("Remove from Favorites"),
                    message: Text("Are you sure you want to remove \"\(songToDelete?.title ?? "this song")\" from your favorites?"),
                    primaryButton: .destructive(Text("Remove")) {
                        if let song = songToDelete, let onDelete = onDelete {
                            onDelete(song)
                        }
                        songToDelete = nil
                    },
                    secondaryButton: .cancel {
                        songToDelete = nil
                    }
                )
            }
        }
    }
} 