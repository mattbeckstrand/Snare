import SwiftUI

public struct SongRow: View {
    let song: Song
    let timestamp: Date?
    let source: String?
    let onAlbumArtTapped: (() -> Void)?
    let onRowTapped: (() -> Void)?
    let onLongPress: (() -> Void)?
    let isSelected: Bool
    let trailingContentPadding: CGFloat
    
    @Environment(\.colorScheme) private var colorScheme
    
    // Convenience initializer for simple usage without timestamp/source
    public init(song: Song, isSelected: Bool = false, onAlbumArtTapped: (() -> Void)? = nil, onRowTapped: (() -> Void)? = nil, onLongPress: (() -> Void)? = nil, trailingContentPadding: CGFloat = 0) {
        self.song = song
        self.timestamp = nil
        self.source = nil
        self.onAlbumArtTapped = onAlbumArtTapped
        self.onRowTapped = onRowTapped
        self.onLongPress = onLongPress
        self.isSelected = isSelected
        self.trailingContentPadding = trailingContentPadding
    }
    
    // Full initializer for usage with timestamp and source
    public init(song: Song, timestamp: Date?, source: String?, isSelected: Bool = false, onAlbumArtTapped: (() -> Void)? = nil, onRowTapped: (() -> Void)? = nil, onLongPress: (() -> Void)? = nil, trailingContentPadding: CGFloat = 0) {
        self.song = song
        self.timestamp = timestamp
        self.source = source
        self.onAlbumArtTapped = onAlbumArtTapped
        self.onRowTapped = onRowTapped
        self.onLongPress = onLongPress
        self.isSelected = isSelected
        self.trailingContentPadding = trailingContentPadding
    }
    
    // Card styling to match home view cards
    private var cardBackground: Color {
        colorScheme == .dark ? Color(.secondarySystemBackground) : Color(.systemBackground)
    }
    
    private var shadowColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.08)
    }
    
    private var borderColor: Color {
        colorScheme == .dark ? Color.primary.opacity(0.1) : Color.primary.opacity(0.05)
    }
    
    public var body: some View {
        HStack(spacing: 16) {
            // Album Artwork (with intelligent fallback)
            ArtworkView(item: .song(song))
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
                .onTapGesture {
                    onAlbumArtTapped?()
                }
            
            // Song Info
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .appTextStyle(.body)
                    .appForeground(AppColors.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                
                HStack(spacing: 6) {
                    Text(song.artist)
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.secondary)
                        .lineLimit(1)
                    if song.isExplicit == true {
                        Text("E")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(Color.gray.opacity(0.7))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                }
            }
            .padding(.trailing, trailingContentPadding)
            
            Spacer()
            
            // Timestamp and Source (optional)
            if let timestamp = timestamp {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(timestamp.smartTimeAgoDisplay())
                        .appTextStyle(.caption)
                        .appForeground(AppColors.secondary)
                    
                    if let source = source {
                        Text(source.capitalized)
                            .appTextStyle(.caption)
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
        .background(cardBackground)
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(borderColor, lineWidth: 0.5)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(isSelected ? Color.blue : Color.clear, lineWidth: 2)
        )
        .shadow(color: shadowColor, radius: 4, x: 0, y: 2)
        .contentShape(Rectangle())
        .onTapGesture {
            onRowTapped?()
        }
        .onLongPressGesture {
            onLongPress?()
        }
    }
} 