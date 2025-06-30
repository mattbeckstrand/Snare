import SwiftUI

struct ShareDiscoverySheet: View {
    let song: Song
    var onShare: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    
    @State private var selectedShareType: ShareType = .discovery
    @State private var shareMessage: String = ""
    @State private var isSharing = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                // Song info
                HStack(spacing: 16) {
                    if !song.albumArtUrl.isEmpty {
                        CachedAsyncImage(urlString: song.albumArtUrl) { image in
                            image.resizable().aspectRatio(contentMode: .fit)
                        } placeholder: {
                            Color(.systemGray5)
                        }
                        .frame(width: 60, height: 60)
                        .cornerRadius(8)
                    } else {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(.systemGray5))
                            .frame(width: 60, height: 60)
                            .overlay(
                                Image(systemName: "music.note")
                                    .foregroundColor(.gray)
                            )
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(song.title)
                            .font(.headline)
                            .lineLimit(2)
                        Text(song.artist)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    
                    Spacer()
                }
                .padding(.horizontal)
                
                Divider()
                
                // Share type selection
                VStack(alignment: .leading, spacing: 16) {
                    Text("How do you want to share this?")
                        .font(.headline)
                        .padding(.horizontal)
                    
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ShareTypeButton(
                            shareType: .discovery,
                            icon: "sparkles",
                            title: "Discovery",
                            subtitle: "Just found this gem!",
                            isSelected: selectedShareType == .discovery
                        ) {
                            selectedShareType = .discovery
                        }
                        
                        ShareTypeButton(
                            shareType: .recommendation,
                            icon: "hand.thumbsup.fill",
                            title: "Recommend",
                            subtitle: "You should hear this",
                            isSelected: selectedShareType == .recommendation
                        ) {
                            selectedShareType = .recommendation
                        }
                        
                        ShareTypeButton(
                            shareType: .favorite,
                            icon: "heart.fill",
                            title: "Favorite",
                            subtitle: "This is amazing",
                            isSelected: selectedShareType == .favorite
                        ) {
                            selectedShareType = .favorite
                        }
                    }
                    .padding(.horizontal)
                }
                
                // Optional message
                VStack(alignment: .leading, spacing: 8) {
                    Text("Add a message (optional)")
                        .font(.headline)
                        .padding(.horizontal)
                    
                    ZStack(alignment: .topLeading) {
                        if shareMessage.isEmpty {
                            Text("Tell your friends why they should check this out...")
                                .foregroundColor(.gray)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 8)
                        }
                        TextEditor(text: $shareMessage)
                            .frame(height: 80)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                    }
                    .padding(.horizontal)
                }
                
                Spacer()
                
                // Share button
                Button(action: shareDiscovery) {
                    HStack {
                        if isSharing {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 16))
                        }
                        Text(isSharing ? "Sharing..." : "Share Discovery")
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.blue)
                    .cornerRadius(12)
                }
                .disabled(isSharing)
                .padding(.horizontal)
                .padding(.bottom)
            }
            .navigationTitle("Share Discovery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
        }
    }
    
    private func shareDiscovery() {
        isSharing = true
        Task {
            do {
                print("🔥 [ShareDiscovery] Starting share: \(selectedShareType.rawValue)")
                try await SupabaseService.shared.promoteToShare(
                    song: song,
                    shareType: selectedShareType,
                    message: shareMessage.isEmpty ? nil : shareMessage
                )
                print("✅ [ShareDiscovery] Share successful!")
                
                await MainActor.run {
                    dismiss()
                    onShare?()
                }
            } catch {
                print("❌ [ShareDiscovery] Failed: \(error)")
                await MainActor.run {
                    isSharing = false
                    // TODO: Show error alert
                }
            }
        }
    }
}

struct ShareTypeButton: View {
    let shareType: ShareType
    let icon: String
    let title: String
    let subtitle: String
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 24))
                    .foregroundColor(isSelected ? .white : .blue)
                
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(isSelected ? .white : .primary)
                
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(isSelected ? .white.opacity(0.8) : .secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(height: 80)
            .frame(maxWidth: .infinity)
            .background(isSelected ? Color.blue : Color(.systemGray6))
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color.blue : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

#Preview {
    ShareDiscoverySheet(song: Song(
        id: UUID(),
        title: "Sample Song",
        artist: "Sample Artist",
        album: "Sample Album",
        albumArtUrl: "",
        duration: 180,
        genre: nil,
        releaseDate: nil,
        createdAt: Date(),
        spotifyId: nil,
        appleMusicId: nil,
        previewUrl: nil,
        externalUrls: nil,
        playedAt: Date()
    ))
} 