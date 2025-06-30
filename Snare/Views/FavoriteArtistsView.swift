import SwiftUI

struct FavoriteArtistsView: View {
    @Binding var favoriteArtists: [String]
    @Binding var ratings: [String: Int]
    let profileViewModel: ProfileViewModel
    var onSelect: (String) -> Void
    var onDelete: ((String) -> Void)?
    var onUpdate: (() -> Void)?
    
    let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(favoriteArtists, id: \.self) { artist in
                        VStack(spacing: 8) {
                            Button(action: { onSelect(artist) }) {
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color(.systemGray5))
                                    .frame(width: 110, height: 110)
                                    .overlay(
                                        Image(systemName: "person.2.fill")
                                            .font(.largeTitle)
                                            .foregroundColor(.gray)
                                    )
                            }
                            
                            VStack(spacing: 4) {
                                Text(artist)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.black)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                
                                // Rating stars
                                let rating = ratings[artist] ?? 0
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
                                Button(role: .destructive, action: { onDelete(artist) }) {
                                    Label("Remove from Favorites", systemImage: "heart.slash")
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Favorite Artists")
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