import SwiftUI

// MARK: - Generic Share Discovery Sheet
struct ShareDiscoverySheet: View {
    enum MediaType {
        case song(Song)
        case album(Album)
        case artist(String)
        
        var title: String {
            switch self {
            case .song(let song): return song.title
            case .album(let album): return album.title
            case .artist(let artist): return artist
            }
        }
        
        var artist: String {
            switch self {
            case .song(let song): return song.artist
            case .album(let album): return album.artist
            case .artist(let artist): return artist
            }
        }
        
        var subtitle: String? {
            switch self {
            case .song(let song): return song.album
            case .album: return nil
            case .artist: return nil
            }
        }
        
        var artworkUrl: String? {
            switch self {
            case .song(let song): return song.albumArtUrl
            case .album(let album): return album.artworkUrl
            case .artist: return nil
            }
        }
    }
    
    let mediaType: MediaType
    var onShare: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    
    @State private var selectedShareType: ShareType = .discovery
    @State private var shareMessage: String = ""
    @State private var isSharing = false
    @State private var showErrorAlert = false
    @State private var errorMessage = ""
    
    // Convenience initializers
    init(song: Song, onShare: (() -> Void)? = nil) {
        self.mediaType = .song(song)
        self.onShare = onShare
    }
    
    init(album: Album, onShare: (() -> Void)? = nil) {
        self.mediaType = .album(album)
        self.onShare = onShare
    }
    
    init(artist: String, onShare: (() -> Void)? = nil) {
        self.mediaType = .artist(artist)
        self.onShare = onShare
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 28) {
                // Media info
                HStack(spacing: 16) {
                    mediaArtworkView
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(mediaType.title)
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                            .lineLimit(2)
                        Text(mediaType.artist)
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        if let subtitle = mediaType.subtitle {
                            Text(subtitle)
                                .font(.system(size: 13, weight: .regular, design: .rounded))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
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
                        Text(isSharing ? "Sharing…" : "Share")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.black)
                    .cornerRadius(14)
                }
                .disabled(isSharing)
                .padding(.horizontal)
                .padding(.bottom)
            }
            .navigationTitle("Share Discovery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { dismiss() }) {
                        Text("Cancel")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundColor(.black)
                    }
                }
            }
        }
        .alert("Error Sharing", isPresented: $showErrorAlert) {
            Button("OK") { }
        } message: {
            Text(errorMessage)
        }
    }
    
    @ViewBuilder
    private var mediaArtworkView: some View {
        switch mediaType {
        case .song(let song):
            MusicArtworkView(song: song)
                .frame(width: 80, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .shadow(radius: 4)
        case .album(let album):
            let artworkUrl = album.artworkUrl
            if !artworkUrl.isEmpty {
                AsyncImage(url: URL(string: artworkUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.title)
                                .foregroundColor(.gray)
                        )
                }
                .frame(width: 80, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .shadow(radius: 4)
            } else {
                Rectangle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 80, height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.title)
                            .foregroundColor(.gray)
                    )
            }
        case .artist:
            Rectangle()
                .fill(Color.gray.opacity(0.3))
                .frame(width: 80, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(
                    Image(systemName: "person.fill")
                        .font(.title)
                        .foregroundColor(.gray)
                )
        }
    }
    
    private func shareDiscovery() {
        isSharing = true
        Task {
            do {
                switch mediaType {
                case .song(let song):
                    try await SupabaseService.shared.promoteToShare(
                        song: song,
                        shareType: selectedShareType,
                        shareMessage: shareMessage.isEmpty ? nil : shareMessage
                    )
                case .album(let album):
                    try await SupabaseService.shared.promoteAlbumToShare(
                        album: album,
                        shareType: selectedShareType,
                        shareMessage: shareMessage.isEmpty ? nil : shareMessage
                    )
                case .artist(let artist):
                    try await SupabaseService.shared.promoteArtistToShare(
                        artist: artist,
                        shareType: selectedShareType,
                        shareMessage: shareMessage.isEmpty ? nil : shareMessage
                    )
                }
                
                await MainActor.run {
                    dismiss()
                    onShare?()
                }
            } catch {
                await MainActor.run {
                    isSharing = false
                    errorMessage = error.localizedDescription
                    showErrorAlert = true
                }
            }
        }
    }
}

// MARK: - Legacy Support (for backward compatibility)
extension ShareDiscoverySheet {
    static func forSong(_ song: Song, onShare: (() -> Void)? = nil) -> ShareDiscoverySheet {
        return ShareDiscoverySheet(song: song, onShare: onShare)
    }
    
    static func forAlbum(_ album: Album, onShare: (() -> Void)? = nil) -> ShareDiscoverySheet {
        return ShareDiscoverySheet(album: album, onShare: onShare)
    }
    
    static func forArtist(_ artist: String, onShare: (() -> Void)? = nil) -> ShareDiscoverySheet {
        return ShareDiscoverySheet(artist: artist, onShare: onShare)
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
                    .foregroundColor(isSelected ? .white : .primary)
                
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
            .background(isSelected ? Color.black : Color(.systemGray6))
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color.black : Color.clear, lineWidth: 2)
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
        playedAt: Date(),
        isrc: nil
    ))
} 