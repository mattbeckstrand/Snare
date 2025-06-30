import SwiftUI

struct CompactFeedRow: View {
    let listeningHistory: ListeningHistory
    
    private var user: Profile? { listeningHistory.user }
    private var song: Song? { listeningHistory.song }
    
    var body: some View {
        if let user = user, let song = song {
            HStack(spacing: 12) {
                // User Avatar
                ProfileAvatar.small(avatarUrl: user.avatar_url)
                
                // Text Content
                VStack(alignment: .leading, spacing: 2) {
                    Text(user.display_name ?? user.username ?? "Someone")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                    +
                    Text(" listened to ")
                        .font(.system(size: 14, weight: .regular, design: .rounded))
                        .foregroundColor(.secondary)
                    +
                    Text(song.title)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                }
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                
                // Timestamp
                Text(listeningHistory.timestamp, style: .time)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
            }
            .padding(.vertical, 8)
        } else {
            // Placeholder for missing data, though this shouldn't be shown
            // in a production environment with good data integrity.
            HStack {
                Circle().fill(Color.gray.opacity(0.1)).frame(width: 40, height: 40)
                Text("Loading activity...")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
            }
        }
    }
} 