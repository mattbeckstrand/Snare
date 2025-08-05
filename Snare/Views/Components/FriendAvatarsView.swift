import SwiftUI
import Kingfisher

struct FriendAvatarsView: View {
    let users: [User]

    var body: some View {
        HStack(spacing: -10) {
            ForEach(users.prefix(5)) { user in
                KFImage(URL(string: user.avatarUrl ?? ""))
                    .placeholder {
                        Circle()
                            .fill(Color(.systemGray4))
                            .frame(width: 32, height: 32)
                            .overlay(
                                Image(systemName: "person.fill")
                                    .font(.system(size: 12))
                                    .foregroundColor(.gray)
                            )
                    }
                    .fade(duration: 0.25)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 32, height: 32)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.black, lineWidth: 2))
            }
        }
    }
} 
