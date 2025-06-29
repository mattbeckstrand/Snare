import SwiftUI

public struct FriendsActivityRow: View {
    let user: User
    let song: Song
    let timestamp: Date
    
    public init(user: User, song: Song, timestamp: Date) {
        self.user = user
        self.song = song
        self.timestamp = timestamp
    }
    
    public var body: some View {
        HStack(spacing: 16) {
            // User avatar
            if let avatarURLString = user.avatarUrl, let url = URL(string: avatarURLString) {
                AsyncImage(url: url) { image in
                    image.resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 48, height: 48)
                        .clipShape(Circle())
                } placeholder: {
                    Circle()
                        .fill(Color.gray.opacity(0.2))
                        .frame(width: 48, height: 48)
                }
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .frame(width: 48, height: 48)
                    .foregroundColor(.gray)
            }
            
            // Song info
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(user.username)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                    Text("listened to")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                
                Text(song.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                
                Text(song.artist)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
            }
            
            Spacer()
            
            // Timestamp
            Text(timestamp, style: .time)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundColor(.gray)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white)
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
    }
} 