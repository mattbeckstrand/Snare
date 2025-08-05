import SwiftUI
import Kingfisher

struct GroupedListeningRow: View {
    let user: Profile
    let items: [ListeningHistory]

    private var albumName: String {
        items.first?.song?.album ?? "an album"
    }

    private var artistName: String {
        items.first?.song?.artist ?? "an artist"
    }

    private var albumArtURL: URL? {
        items.first?.song?.artworkURL
    }

    private var summaryText: some View {
        HStack(spacing: 0) {
            Text(user.display_name ?? user.username ?? "Someone")
                .fontWeight(.semibold)
            Text(" listened to \(items.count) songs from ")
                .fontWeight(.regular)
            Text(albumName)
                .fontWeight(.semibold)
        }
        .appTextStyle(.secondary)
        .foregroundColor(.primary)
    }

    private var headerView: some View {
        HStack(spacing: 12) {
            if let userID = UUID(uuidString: user.id) {
                NavigationLink(destination: UserProfileView(userID: userID)) {
                    ProfileAvatar(avatarUrl: user.avatar_url, size: 40)
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                ProfileAvatar(avatarUrl: user.avatar_url, size: 40)
            }
            summaryText
            Spacer()
        }
    }

    private var albumDetailsView: some View {
        HStack(alignment: .top, spacing: 16) {
            KFImage(albumArtURL)
                .placeholder {
                    Rectangle()
                        .fill(Color.gray.opacity(0.15))
                        .frame(width: 80, height: 80)
                        .cornerRadius(8)
                        .overlay(
                            Image(systemName: "opticaldisc")
                                .font(.system(size: 40))
                                .foregroundColor(.gray.opacity(0.5))
                        )
                }
                .fade(duration: 0.25)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 80, height: 80)
                .cornerRadius(8)
                .clipped()

            VStack(alignment: .leading, spacing: 6) {
                ForEach(items.prefix(4)) { item in
                    HStack {
                        Text(item.song?.title ?? "Unknown Track")
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                        Spacer()
                        Text(item.timestamp.timeAgoDisplay())
                            .appTextStyle(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                if items.count > 4 {
                    Text("+\(items.count - 4) more tracks")
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                        .padding(.top, 4)
                }
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerView
            albumDetailsView
        }
        .padding(16)
        .background(Color(.systemGray6))
        .cornerRadius(16)
    }
} 
