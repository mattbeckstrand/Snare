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
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                userAvatar
                VStack(alignment: .leading, spacing: 8) {
                    Text(user.username)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundColor(.primary)
                    
                    songInfo
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                
                VStack(alignment: .trailing, spacing: 8) {
                    Text(timestamp, style: .time)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                    
                    VStack(spacing: 4) {
                        HStack(spacing: 4) {
                            Image(systemName: "star.bubble")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.amber)
                            
                            Text("Review")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundColor(.amber)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(Color.amber.opacity(0.08))
                        )
                        
                        if let rating = review.rating, rating > 0 {
                            starRating
                        }
                    }
                }
            }
            .padding(20)
            
            if let reviewText = review.review, !reviewText.isEmpty {
                reviewTextCard
            }
        }
        .background(backgroundView)
    }
    
    private var userAvatar: some View {
        ProfileAvatar.medium(avatarUrl: user.avatarUrl)
    }
    
    private var songInfo: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let title = review.title, let artist = review.artist {
                Text(title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                
                Text(artist)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: getItemTypeIcon())
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Text("\(review.itemType.capitalized) Review")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(.primary)
                }
            }
        }
    }
    
    private var starRating: some View {
        HStack(spacing: 2) {
            ForEach(0..<5) { index in
                Image(systemName: index < Int(review.rating ?? 0) ? "star.fill" : "star")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(index < Int(review.rating ?? 0) ? .amber : .secondary.opacity(0.3))
            }
        }
    }
    
    private var reviewTextCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
                .background(Color(.systemGray4))
            
            Text(review.review!)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(.secondary)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    
    private var backgroundView: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(Color(.systemBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color(.systemGray5), lineWidth: 1)
            )
            .shadow(
                color: Color.black.opacity(0.04),
                radius: 8,
                x: 0,
                y: 2
            )
    }
    
    private func getItemTypeIcon() -> String {
        switch review.itemType.lowercased() {
        case "song":
            return "music.note"
        case "album":
            return "square.stack"
        case "artist":
            return "person.wave.2"
        default:
            return "star"
        }
    }
}

extension Color {
    // static let amber = Color(red: 1.0, green: 0.7, blue: 0.0) // Duplicate moved to ViewExtensions.swift
} 