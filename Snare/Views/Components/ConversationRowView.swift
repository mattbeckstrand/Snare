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
            ZStack {
                AvatarView(url: avatarURL)
                    .frame(width: 52, height: 52)
                if isUnread {
                    Circle()
                        .stroke(LinearGradient(colors: [Color.blue.opacity(0.9), Color.purple.opacity(0.9)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2)
                        .frame(width: 56, height: 56)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(title)
                        .font(.headline.weight(isUnread ? .bold : .regular))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    if isUnread {
                        Text("NEW")
                            .font(.caption2).fontWeight(.bold)
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.blue))
                    }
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
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(colors: [
                        Color(UIColor.secondarySystemBackground),
                        Color(UIColor.secondarySystemBackground).opacity(0.9)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
        )
        .shadow(color: Color.black.opacity(0.10), radius: 10, x: 0, y: 6)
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


