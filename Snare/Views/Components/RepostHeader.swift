import SwiftUI

struct RepostHeader: View {
    let reposter: Profile
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
            Text("\(reposter.displayName ?? reposter.username ?? "Someone") reposted")
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding(.leading, 4)
    }
}

#if DEBUG
struct RepostHeader_Previews: PreviewProvider {
    static var previews: some View {
        let profile = Profile(id: UUID().uuidString, username: "alice", display_name: "Alice", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil)
        RepostHeader(reposter: profile)
            .previewLayout(.sizeThatFits)
    }
}
#endif 