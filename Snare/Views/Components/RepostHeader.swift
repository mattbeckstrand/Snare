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

 