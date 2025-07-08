import SwiftUI

struct FriendAvatarsView: View {
    let users: [User]

    var body: some View {
        HStack(spacing: -10) {
            ForEach(users.prefix(5)) { user in
                CachedAsyncImage(urlString: user.avatarUrl)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 32, height: 32)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.black, lineWidth: 2))
            }
        }
    }
} 
