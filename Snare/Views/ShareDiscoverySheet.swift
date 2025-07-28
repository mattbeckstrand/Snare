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
                            .appTextStyle(.headline)
                            .lineLimit(2)
                        Text(mediaType.artist)
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        if let subtitle = mediaType.subtitle {
                            Text(subtitle)
                                .appTextStyle(.secondary)
                                .appForeground(AppColors.secondary)
                                .lineLimit(1)
                        }
                    }
                    
                    Spacer()
                }
                .padding(.horizontal)
                
                Divider()
                
                // Discovery sharing info
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        Image(systemName: "person.2.fill")
                            .appTextStyle(.title)
                            .foregroundColor(.blue)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(recommendTitle)
                                .appTextStyle(.headline)
                            Text("Let your friends know about this!")
                                .appTextStyle(.secondary)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.horizontal)
                }
                
                // Optional message
                VStack(alignment: .leading, spacing: 8) {
                    Text("Add a message (optional)")
                        .appTextStyle(.headline)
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
                                .appTextStyle(.body)
                        }
                        Text(isSharing ? "Sending…" : recommendButtonLabel)
                            .appTextStyle(.body)
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.blue)
                    .cornerRadius(14)
                }
                .disabled(isSharing)
                .padding(.horizontal)
                .padding(.bottom)
            }
            .navigationTitle(recommendTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { dismiss() }) {
                        Text("Cancel")
                            .appTextStyle(.body)
                            .foregroundColor(.black)
                    }
                }
            }
        }
        .swipeToGoBack()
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
        
        // Post notification that discovery posting has started
        let discoveryId = UUID().uuidString
        NotificationCenter.default.post(name: .discoveryPostingStarted, object: discoveryId)
        
        Task {
            do {
                guard let userId = AuthService.shared.session?.user.id else {
                    throw NSError(domain: "Auth", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
                }
                let (itemType, itemId, title, artist, album, metadata): (String, String, String?, String?, String?, String?) = {
                    switch mediaType {
                    case .song(let song):
                        let metaDict: [String: Any] = [
                            "type": "song",
                            "title": song.title,
                            "artist": song.artist,
                            "album": song.album ?? "",
                            "albumArtUrl": song.albumArtUrl ?? "",
                            "spotifyId": song.spotifyId ?? "",
                            "appleMusicId": song.appleMusicId ?? ""
                        ]
                        let metaData = try? JSONSerialization.data(withJSONObject: metaDict)
                        let metaJson = metaData.flatMap { String(data: $0, encoding: .utf8) }
                        return ("song", song.id.uuidString, song.title, song.artist, song.album, metaJson)
                    case .album(let album):
                        let metaDict: [String: Any] = [
                            "type": "album",
                            "title": album.title,
                            "artist": album.artist,
                            "artworkUrl": album.artworkUrl ?? "",
                            "spotifyId": album.spotifyId ?? "",
                            "appleMusicId": album.appleMusicId ?? ""
                        ]
                        let metaData = try? JSONSerialization.data(withJSONObject: metaDict)
                        let metaJson = metaData.flatMap { String(data: $0, encoding: .utf8) }
                        return ("album", album.id.uuidString, album.title, album.artist, album.title, metaJson)
                    case .artist(let artist):
                        let metaDict: [String: Any] = [
                            "type": "artist",
                            "artist": artist
                        ]
                        let metaData = try? JSONSerialization.data(withJSONObject: metaDict)
                        let metaJson = metaData.flatMap { String(data: $0, encoding: .utf8) }
                        return ("artist", artist, artist, artist, nil, metaJson)
                    }
                }()
                try await DiscoveryService.shared.createDiscovery(
                    userId: userId.uuidString,
                    itemType: itemType,
                    itemId: itemId,
                    title: title,
                    artist: artist,
                    album: album,
                    message: shareMessage,
                    metadata: metadata
                )
                await MainActor.run {
                    dismiss()
                    onShare?()
                    // Navigate to Home tab to show the new discovery immediately
                    NotificationCenter.default.post(name: NSNotification.Name("SwitchToTab"), object: nil, userInfo: ["tabIndex": 0])
                    NotificationCenter.default.post(name: .dismissRecentPlays, object: nil)
                    // Post immediate notification for UI feedback
                    NotificationCenter.default.post(name: .discoveryCreated, object: nil)
                }
                
                // Fetch the discovery we just created in background and post detailed notification
                Task.detached(priority: .background) {
                    // Wait a moment for database consistency
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                    let latest = await DiscoveryService.shared.fetchLatestDiscovery(for: userId.uuidString)
                    if let disc = latest {
                        await MainActor.run {
                            NotificationCenter.default.post(name: .discoveryUpdated, object: disc)
                        }
                        print("✅ [ShareDiscoverySheet] Posted detailed discovery notification with data")
                    } else {
                        print("⚠️ [ShareDiscoverySheet] Could not find newly created discovery")
                    }
                }
            } catch {
                await MainActor.run {
                    isSharing = false
                    errorMessage = error.localizedDescription
                    showErrorAlert = true
                    
                    // Post notification that discovery posting failed
                    NotificationCenter.default.post(name: .discoveryPostingFailed, object: error)
                }
            }
        }
    }

    private var recommendTitle: String {
        switch mediaType {
        case .song: return "Recommend Song"
        case .album: return "Recommend Album"
        case .artist: return "Recommend Artist"
        }
    }

    private var recommendButtonLabel: String {
        switch mediaType {
        case .song: return "Recommend Song"
        case .album: return "Recommend Album"
        case .artist: return "Recommend Artist"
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