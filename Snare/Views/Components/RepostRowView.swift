import SwiftUI

struct RepostRowView: View {
    let repost: Repost
    @State private var showContentDetail = false
    @State private var showCommentDetail = false
    @State private var showReviewDetail = false
    @State private var showDiscoveryDetail = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Repost header (like X/Twitter)
            HStack(spacing: 8) {
                Image(systemName: "arrow.2.squarepath.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.green)
                
                Text("You reposted")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.secondary)
                
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 4)
            
            // Original content (like X/Twitter)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    // Original author's profile picture
                    originalAuthorAvatar
                    
                    VStack(alignment: .leading, spacing: 4) {
                        // Original author info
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
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .onTapGesture {
                    navigateToOriginalContent()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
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
        if let profile = originalAuthorProfile {
            ProfileAvatar(avatarUrl: profile.avatar_url, size: 40)
        } else {
            Image(systemName: "person.circle.fill")
                .font(.system(size: 40))
                .foregroundColor(.secondary)
        }
    }
    
    @ViewBuilder
    private var originalAuthorInfo: some View {
        HStack(spacing: 4) {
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
    
    @ViewBuilder
    private var originalContent: some View {
        switch repost.contentType {
        case .review:
            if let content = repost.content {
                VStack(alignment: .leading, spacing: 4) {
                    if let title = content.title, !title.isEmpty {
                        Text(title)
                            .appTextStyle(.body)
                            .fontWeight(.medium)
                            .foregroundColor(.primary)
                    }
                    
                    if let review = content.review, !review.isEmpty {
                        Text(review)
                            .appTextStyle(.body)
                            .foregroundColor(.primary)
                            .lineLimit(3)
                    }
                    
                    if let rating = content.rating {
                        HStack(spacing: 4) {
                            ForEach(1...5, id: \.self) { star in
                                Image(systemName: star <= Int(rating) ? "star.fill" : "star")
                                    .font(.system(size: 12))
                                    .foregroundColor(.yellow)
                            }
                        }
                    }
                }
            } else {
                Text("Review content")
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
            }
            
        case .discovery:
            if let discovery = repost.discovery {
                VStack(alignment: .leading, spacing: 4) {
                    if let title = discovery.title, !title.isEmpty {
                        Text(title)
                            .appTextStyle(.body)
                            .fontWeight(.medium)
                            .foregroundColor(.primary)
                    }
                    
                    if let message = discovery.message, !message.isEmpty {
                        Text(message)
                            .appTextStyle(.body)
                            .foregroundColor(.primary)
                            .lineLimit(3)
                    }
                }
            } else {
                Text("Discovery content")
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
            }
            
        case .comment:
            if let comment = repost.comment {
                Text(comment.content)
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(3)
            } else if let discoveryComment = repost.discoveryComment {
                Text(discoveryComment.content)
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(3)
            } else {
                Text("Comment content")
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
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