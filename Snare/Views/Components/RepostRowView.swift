import SwiftUI

struct RepostRowView: View {
    let repost: Repost
    @State private var showContentDetail = false
    @State private var showCommentDetail = false
    @State private var showReviewDetail = false
    @State private var showDiscoveryDetail = false
    
    // Check if this is a self-repost
    private var isSelfRepost: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id else { return false }
        return repost.userId == currentUserId && originalAuthorProfile?.id == currentUserId.uuidString
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Repost header (like X/Twitter) - consistent for all reposts
            HStack(spacing: 8) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.blue)
                
                Text("You reposted")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                
                Spacer()
                
                // Add timestamp for repost action
                Text(timeAgoString(from: repost.createdAt))
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 0)
            .padding(.vertical, 8)
            
            // Original content container - always show original content consistently
            HStack(alignment: .top, spacing: 12) {
                // Always show original author's profile picture
                originalAuthorAvatar
                
                VStack(alignment: .leading, spacing: 6) {
                    // Always show original author info
                    originalAuthorInfo
                    
                    // Original content
                    originalContent
                    
                    // Original timestamp
                    Text(timeAgoString(from: originalContentDate))
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
            }
            .padding(.top, 4)
            .contentShape(Rectangle()) // Make entire area tappable
            .onTapGesture {
                navigateToOriginalContent()
            }
        }
        .padding(.vertical, 12) // Consistent vertical padding with other components
        .fullScreenCover(isPresented: $showCommentDetail) {
            if let comment = repost.comment {
                CommentDetailView(comment: comment, parent: getParentType(for: comment))
            } else if let discoveryComment = repost.discoveryComment {
                CommentDetailView(comment: discoveryComment, parent: getParentType(for: discoveryComment))
            }
        }
        .fullScreenCover(isPresented: $showReviewDetail) {
            if let content = repost.content {
                ReviewDetailView(favorite: content, profile: content.user)
            }
        }
        .fullScreenCover(isPresented: $showDiscoveryDetail) {
            if let discovery = repost.discovery {
                DiscoveryDetailView(discovery: discovery, profile: discovery.user)
            }
        }
    }
    
    // MARK: - Computed Properties
    
    @ViewBuilder
    private var originalAuthorAvatar: some View {
        if let profile = originalAuthorProfile, let userID = UUID(uuidString: profile.id) {
            NavigationLink(destination: UserProfileView(userID: userID)) {
                ProfileAvatar(avatarUrl: profile.avatar_url, size: 40)
            }
            .buttonStyle(PlainButtonStyle())
        } else {
            Image(systemName: "person.circle.fill")
                .font(.system(size: 40))
                .foregroundColor(.secondary)
        }
    }
    
    @ViewBuilder
    private var originalAuthorInfo: some View {
        HStack(alignment: .top, spacing: 0) {
            if let profile = originalAuthorProfile, let userID = UUID(uuidString: profile.id) {
                NavigationLink(destination: UserProfileView(userID: userID)) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(originalAuthorName)
                            .appTextStyle(.secondary)
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)
                        
                        if let username = originalAuthorUsername {
                            Text("@\(username)")
                                .appTextStyle(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(originalAuthorName)
                        .appTextStyle(.secondary)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                    
                    if let username = originalAuthorUsername {
                        Text("@\(username)")
                            .appTextStyle(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            
            Spacer()
        }
    }
    
    @ViewBuilder
    private var originalContent: some View {
        switch repost.contentType {
        case .review:
            if let content = repost.content {
                VStack(alignment: .leading, spacing: 6) {
                    // Title with better styling
                    if let title = content.title, !title.isEmpty {
                        Text(title)
                            .appTextStyle(.body)
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)
                            .lineLimit(2)
                    }
                    
                    // Review text with better formatting
                    if let review = content.review, !review.isEmpty {
                        Text(review)
                            .appTextStyle(.secondary)
                            .foregroundColor(.primary)
                            .lineLimit(4)
                            .multilineTextAlignment(.leading)
                    }
                    
                    // Star rating display
                    if let rating = content.rating, rating > 0 {
                        HStack(spacing: 2) {
                            ForEach(1...5, id: \.self) { star in
                                Image(systemName: star <= Int(round(rating)) ? "star.fill" : "star")
                                    .font(.system(size: 12))
                                    .foregroundColor(.yellow)
                            }
                        }
                        .padding(.top, 2)
                    }
                }
            } else {
                Text("Review content")
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
                    .italic()
            }
            
        case .discovery:
            if let discovery = repost.discovery {
                VStack(alignment: .leading, spacing: 6) {
                    if let title = discovery.title, !title.isEmpty {
                        Text(title)
                            .appTextStyle(.body)
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)
                            .lineLimit(2)
                    }
                    
                    if let message = discovery.message, !message.isEmpty {
                        Text(message)
                            .appTextStyle(.secondary)
                            .foregroundColor(.primary)
                            .lineLimit(4)
                            .multilineTextAlignment(.leading)
                    }
                }
            } else {
                Text("Discovery content")
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
                    .italic()
            }
            
        case .comment:
            if let comment = repost.comment {
                Text(comment.content)
                    .appTextStyle(.secondary)
                    .foregroundColor(.primary)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
            } else if let discoveryComment = repost.discoveryComment {
                Text(discoveryComment.content)
                    .appTextStyle(.secondary)
                    .foregroundColor(.primary)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
            } else {
                Text("Comment content")
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
                    .italic()
            }
        }
    }
    
    // MARK: - Helper Properties
    
    private var originalAuthorProfile: Profile? {
        switch repost.contentType {
        case .review:
            return repost.content?.user
        case .discovery:
            return repost.discovery?.user
        case .comment:
            return repost.comment?.author ?? repost.discoveryComment?.author
        }
    }
    
    private var originalAuthorName: String {
        if let profile = originalAuthorProfile {
            return profile.displayName ?? profile.username ?? "Unknown User"
        }
        return "Unknown User"
    }
    
    private var originalAuthorUsername: String? {
        return originalAuthorProfile?.username
    }
    
    private var originalContentDate: Date {
        switch repost.contentType {
        case .review:
            return repost.content?.createdAt ?? repost.createdAt
        case .discovery:
            return repost.discovery?.createdAt ?? repost.createdAt
        case .comment:
            return repost.comment?.createdAt ?? repost.discoveryComment?.createdAt ?? repost.createdAt
        }
    }
    
    // MARK: - Navigation Functions
    
    private func navigateToOriginalContent() {
        switch repost.contentType {
        case .review:
            if repost.content != nil {
                showReviewDetail = true
            }
        case .discovery:
            if repost.discovery != nil {
                showDiscoveryDetail = true
            }
        case .comment:
            if repost.comment != nil || repost.discoveryComment != nil {
                showCommentDetail = true
            }
        }
    }
    
    private func getParentType(for comment: Codable) -> TwitterCommentRow.ParentType {
        if let reviewComment = comment as? ReviewComment {
            return .review(id: reviewComment.reviewId)
        } else if let discoveryComment = comment as? DiscoveryComment {
            return .discovery(id: discoveryComment.discoveryId)
        } else {
            return .review(id: "")
        }
    }
}

// Helper function for time ago string
private func timeAgoString(from date: Date) -> String {
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .abbreviated
    return formatter.localizedString(for: date, relativeTo: Date())
} 