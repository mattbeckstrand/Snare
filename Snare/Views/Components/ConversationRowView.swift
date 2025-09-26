import SwiftUI
import Kingfisher

struct ConversationRowView: View {
    let title: String
    let subtitle: String
    let avatarURL: String?
    let timestamp: Date?
    let isUnread: Bool

    init(title: String, subtitle: String, avatarURL: String?, timestamp: Date? = nil, isUnread: Bool = false) {
        self.title = title
        self.subtitle = subtitle
        self.avatarURL = avatarURL
        self.timestamp = timestamp
        self.isUnread = isUnread
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                AvatarView(url: avatarURL)
                    .frame(width: 56, height: 56)
                if isUnread {
                    Circle()
                        .fill(Color.blue)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(Color.white, lineWidth: 2))
                        .offset(x: 2, y: 2)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(title)
                        .font(.system(size: 17, weight: isUnread ? .semibold : .regular))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    if let ts = timestamp {
                        Text(Self.timestampFormatter.string(from: ts))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    private static let timestampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f
    }()
}

private struct AvatarView: View {
    let url: String?
    var body: some View {
        Group {
            if let urlString = url, !urlString.isEmpty, let remote = URL(string: urlString) {
                KFImage(remote)
                    .placeholder {
                        ZStack { Circle().fill(Color.gray.opacity(0.2)); Image(systemName: "person.fill").foregroundColor(.secondary) }
                    }
                    .cancelOnDisappear(true)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack { Circle().fill(Color.gray.opacity(0.2)); Image(systemName: "person.fill").foregroundColor(.secondary) }
            }
        }
        .clipShape(Circle())
    }
}

// Skeleton for conversation row during loading
struct ConversationRowSkeleton: View {
    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color.gray.opacity(0.25))
                .frame(width: 56, height: 56)
                .shimmer()
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.gray.opacity(0.3))
                    .frame(height: 16)
                    .shimmer()
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 12)
                    .frame(maxWidth: 220, alignment: .leading)
                    .shimmer()
            }
        }
        .padding(.vertical, 8)
    }
}

#Preview {
    ConversationRowView(
        title: "Jane Doe",
        subtitle: "Last message preview goes here...",
        avatarURL: nil,
        timestamp: Date()
    )
    .padding()
}


