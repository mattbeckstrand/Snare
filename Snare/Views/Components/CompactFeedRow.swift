import SwiftUI

struct CompactFeedRow: View {
    let listeningHistory: ListeningHistory
    
    private var user: Profile? { listeningHistory.user }
    private var song: Song? { listeningHistory.song }
    
    var body: some View {
        if let user = user, let song = song {
            HStack(spacing: 12) {
                // User Avatar
                if let userID = UUID(uuidString: user.id) {
                    NavigationLink(destination: UserProfileView(userID: userID)) {
                        ProfileAvatar.small(avatarUrl: user.avatar_url)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    ProfileAvatar.small(avatarUrl: user.avatar_url)
                }
                
                // Text Content
                VStack(alignment: .leading, spacing: 2) {
                    Text(user.display_name ?? user.username ?? "Someone")
                        .appTextStyle(.secondary)
                    +
                    Text(" listened to ")
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.secondary)
                    +
                    Text(song.title)
                        .appTextStyle(.secondary)
                }
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                
                // Timestamp
                Text(listeningHistory.timestamp.smartTimeAgoDisplay())
                    .appTextStyle(.caption)
                    .appForeground(AppColors.secondary)
            }
            .padding(.vertical, 8)
        } else {
            // Placeholder for missing data, though this shouldn't be shown
            // in a production environment with good data integrity.
            HStack {
                Circle().fill(Color.gray.opacity(0.1)).frame(width: 40, height: 40)
                Text("Loading activity…")
                    .appTextStyle(.secondary)
                    .appForeground(AppColors.secondary)
            }
        }
    }
} 