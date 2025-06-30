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
    
    public var body: some View {
        HStack(spacing: 16) {
            // Album Artwork
            CachedAsyncImage(urlString: song.albumArtUrl) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 50, height: 50)
                    .cornerRadius(6)
                    .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
            } placeholder: {
                Image(systemName: "photo")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 50, height: 50)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(6)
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