import SwiftUI

struct RepostHeader: View {
    let reposter: Profile
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .appTextStyle(.caption)
                .foregroundColor(.secondary)
            Text("\(reposter.displayName ?? reposter.username ?? "Someone") reposted")
                .appTextStyle(.caption)
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding(.leading, 4)
    }
}

 