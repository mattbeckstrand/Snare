import SwiftUI

struct ReviewActivityRow: View {
    let user: User
    let review: UserFavorite
    let timestamp: Date
    
    init(user: User, review: UserFavorite, timestamp: Date) {
        self.user = user
        self.review = review
        self.timestamp = timestamp
    }
    
    var body: some View {
        HStack(spacing: 16) {
            userAvatar
            reviewContent
            Spacer()
            timestampView
        }
        .padding(12)
        .background(backgroundView)
    }
    
    private var userAvatar: some View {
        Group {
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
        }
    }
    
    private var reviewContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            reviewHeader
            songInfo
            reviewText
        }
    }
    
    private var reviewHeader: some View {
        HStack {
            Text(user.username)
                .font(.system(size: 15, weight: .bold, design: .rounded))
            Text("reviewed")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundColor(.gray)
            
            starRating
        }
    }
    
    private var starRating: some View {
        HStack(spacing: 2) {
            ForEach(0..<5) { index in
                Image(systemName: index < Int(review.rating ?? 0) ? "star.fill" : "star")
                    .font(.system(size: 10))
                    .foregroundColor(.yellow)
            }
        }
    }
    
    private var songInfo: some View {
        Group {
            if let title = review.title, let artist = review.artist {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Text(artist)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
            } else {
                Text("\(review.itemType) review")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
            }
        }
    }
    
    private var reviewText: some View {
        Group {
            if let reviewText = review.review, !reviewText.isEmpty {
                Text(reviewText)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
                    .lineLimit(2)
                    .padding(.top, 2)
            }
        }
    }
    
    private var timestampView: some View {
        Text(timestamp, style: .time)
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundColor(.gray)
    }
    
    private var backgroundView: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(Color.white)
            .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.orange.opacity(0.2), lineWidth: 1)
            )
    }
} 