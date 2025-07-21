import SwiftUI

struct PopularUserCardView: View {
    let profile: Profile
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 12) {
            if let userID = UUID(uuidString: profile.id) {
                NavigationLink(destination: UserProfileView(userID: userID)) {
                    ProfileAvatar(avatarUrl: profile.avatar_url, size: 70)
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                ProfileAvatar(avatarUrl: profile.avatar_url, size: 70)
            }
            Text(profile.displayName ?? profile.username ?? "Unknown")
                .font(.headline)
                .foregroundColor(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
            if let followers = profile.followerCount {
                Text("\(followers) followers")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .frame(width: 140)
        .background(Color(colorScheme == .light ? UIColor.systemBackground : UIColor.secondarySystemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.1), radius: 3, x: 0, y: 2)
    }
}

#Preview {
    PopularUserCardView(profile: Profile(id: UUID().uuidString, username: "musicfan", display_name: "Music Fan", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil))
} 