import SwiftUI

struct FriendAvatarsView: View {
    let friends: [Profile]
    let maxAvatars: Int = 3
    
    var body: some View {
        if friends.isEmpty {
            EmptyView()
        } else {
            HStack(spacing: -4) {
                // Show up to maxAvatars friend avatars
                ForEach(friends.prefix(maxAvatars), id: \.id) { friend in
                    AsyncImage(url: URL(string: friend.avatar_url ?? "")) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Circle()
                            .fill(Color.gray.opacity(0.3))
                            .overlay(
                                Text(String(friend.username?.prefix(1) ?? "?").uppercased())
                                    .font(.system(size: 6, weight: .semibold))
                                    .foregroundColor(.white)
                            )
                    }
                    .frame(width: 16, height: 16)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.white, lineWidth: 1)
                    )
                }
                
                // Show "+" indicator if there are more friends
                if friends.count > maxAvatars {
                    Circle()
                        .fill(Color.gray.opacity(0.7))
                        .frame(width: 16, height: 16)
                        .overlay(
                            Text("+")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(.white)
                        )
                }
            }
        }
    }
} 