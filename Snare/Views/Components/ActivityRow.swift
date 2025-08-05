import SwiftUI

public struct ActivityRow: View {
    let user: User
    let song: Song
    let timestamp: Date
    
    public init(user: User, song: Song, timestamp: Date) {
        self.user = user
        self.song = song
        self.timestamp = timestamp
    }
    
    public var body: some View {
        HStack(spacing: 16) {
            // User avatar
            userAvatar
            
            // Content section - flexible layout
            VStack(alignment: .leading, spacing: 8) {
                // Username only - no action text needed since icon shows activity type
                Text(user.username)
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                
                // Song info
                VStack(alignment: .leading, spacing: 4) {
                    Text(song.title)
                        .appTextStyle(.body)
                        .foregroundColor(.primary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    Text(song.artist)
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            
            // Right side - timestamp and type indicator
            VStack(alignment: .trailing, spacing: 8) {
                Text(timestamp.smartTimeAgoDisplay())
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
                
                // Activity type indicator
                HStack(spacing: 4) {
                    Image(systemName: "headphones")
                        .appTextStyle(.caption)
                        .foregroundColor(.blue)
                    
                    Text("Listening")
                        .appTextStyle(.footnote)
                        .foregroundColor(.blue)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(Color.blue.opacity(0.08))
                )
            }
        }
        .padding(20)
        .background(backgroundView)
    }
    
    private var userAvatar: some View {
        Group {
            if let userID = UUID(uuidString: user.id) {
                NavigationLink(destination: UserProfileView(userID: userID)) {
                    ProfileAvatar.medium(avatarUrl: user.avatarUrl)
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                ProfileAvatar.medium(avatarUrl: user.avatarUrl)
            }
        }
    }
    
    private var backgroundView: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(Color(.systemBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color(.systemGray5), lineWidth: 1)
            )
            .shadow(
                color: Color.black.opacity(0.04),
                radius: 8,
                x: 0,
                y: 2
            )
    }
} 