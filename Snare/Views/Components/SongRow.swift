import SwiftUI

public struct SongRow: View {
    let song: Song
    let timestamp: Date?
    let source: String?
    
    // Convenience initializer for simple usage without timestamp/source
    public init(song: Song) {
        self.song = song
        self.timestamp = nil
        self.source = nil
    }
    
    // Full initializer for usage with timestamp and source
    public init(song: Song, timestamp: Date?, source: String?) {
        self.song = song
        self.timestamp = timestamp
        self.source = source
    }
    
    private var systemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.systemBackground)
        #else
        return Color(.windowBackgroundColor)
        #endif
    }
    
    // Computed property to get the appropriate artwork URL based on source
    private var artworkURL: URL? {
        // If we have a source, use it to determine the appropriate artwork URL
        if let source = source {
            switch source.lowercased() {
            case "spotify":
                // For Spotify, use the albumArtUrl directly if it's a valid URL
                if song.albumArtUrl.hasPrefix("http") {
                    return URL(string: song.albumArtUrl)
                }
                return nil
            case "apple_music", "applemusic":
                // For Apple Music, use the albumArtUrl directly if it's a valid URL
                if song.albumArtUrl.hasPrefix("http") {
                    return URL(string: song.albumArtUrl)
                }
                return nil
            default:
                // For unknown sources, fall back to the song's artworkURL
                return song.artworkURL
            }
        }
        
        // Default to the song's artworkURL
        return song.artworkURL
    }
    
    public var body: some View {
        HStack(spacing: 16) {
            // Album Artwork
            AsyncImage(url: artworkURL) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 50, height: 50)
                        .cornerRadius(6)
                        .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
                case .failure:
                    Image(systemName: "photo")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 50, height: 50)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(6)
                case .empty:
                    ProgressView()
                        .frame(width: 50, height: 50)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(6)
                @unknown default:
                    EmptyView()
                }
            }
            
            // Song Info
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundColor(.primary)
                
                Text(song.artist)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Timestamp and Source (optional)
            if let timestamp = timestamp {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(timestamp, style: .time)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                    
                    if let source = source {
                        Text(source.capitalized)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(source.lowercased() == "spotify" ? Color.green : Color.red)
                            .cornerRadius(4)
                    }
                }
            }
        }
        .padding(12)
        .background(systemBackground)
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.05), radius: 6, x: 0, y: 2)
    }
} 