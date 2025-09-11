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
            AvatarView(url: avatarURL)
                .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.headline.weight(isUnread ? .bold : .regular))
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
                    .font(.subheadline.weight(isUnread ? .semibold : .regular))
                    .foregroundColor(isUnread ? .primary : .secondary)
                    .lineLimit(2)
            }

            if isUnread {
                Circle()
                    .fill(Color.blue)
                    .frame(width: 10, height: 10)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(UIColor.secondarySystemBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
        )
        .shadow(color: Color.black.opacity(0.06), radius: 6, x: 0, y: 3)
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

#Preview {
    ConversationRowView(
        title: "Jane Doe",
        subtitle: "Last message preview goes here...",
        avatarURL: nil,
        timestamp: Date()
    )
    .padding()
}


