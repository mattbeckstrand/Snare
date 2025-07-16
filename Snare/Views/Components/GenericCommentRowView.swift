import SwiftUI

struct GenericCommentRowView: View {
    enum ParentType {
        case review(id: String)
        case discovery(id: String)
    }
    
    let parent: ParentType
    let comment: Codable // Using Codable to be generic, will cast inside
    let onReply: () -> Void
    let onDelete: () -> Void
    var isHighlighted: Bool = false

    @State private var showActionSheet = false
    @State private var showReportSheet = false
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var isLoadingLike = false
    
    @EnvironmentObject private var authViewModel: AuthViewModel

    // Computed properties to extract data from generic comment
    private var commentId: UUID? {
        if let reviewComment = comment as? ReviewComment { return reviewComment.id }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.id }
        return nil
    }
    
    private var author: Profile? {
        if let reviewComment = comment as? ReviewComment { return reviewComment.author }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.author }
        return nil
    }

    private var content: String {
        if let reviewComment = comment as? ReviewComment { return reviewComment.content }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.content }
        return ""
    }
    
    private var createdAt: Date {
        if let reviewComment = comment as? ReviewComment { return reviewComment.createdAt }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.createdAt }
        return Date()
    }

    private var authorId: UUID? {
        if let reviewComment = comment as? ReviewComment { return reviewComment.authorId }
        if let discoveryComment = comment as? DiscoveryComment { return discoveryComment.authorId }
        return nil
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ProfileAvatar.small(avatarUrl: author?.avatar_url)
            
            VStack(alignment: .leading, spacing: 4) {
                // User info and timestamp
                HStack(spacing: 8) {
                    Text(author?.displayName ?? author?.username ?? "Unknown")
                        .font(.system(size: 14, weight: .semibold))
                    Text(timeAgoString(from: createdAt))
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                
                // Comment content
                Text(content)
                    .font(.system(size: 14))
                
                // Action buttons
                HStack(spacing: 24) {
                    Button(action: onReply) {
                        Text("Reply")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                }
            }
            Spacer()
            
            // Like button
            Button(action: toggleLike) {
                VStack(spacing: 2) {
                    Image(systemName: isLiked ? "heart.fill" : "heart")
                        .foregroundColor(isLiked ? .red : .secondary)
                    if likeCount > 0 {
                        Text("\(likeCount)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(isHighlighted ? 8 : 0)
        .background(isHighlighted ? Color.purple.opacity(0.15) : Color.clear)
        .cornerRadius(8)
        .scaleEffect(isHighlighted ? 1.02 : 1.0)
        .animation(.spring(), value: isHighlighted)
        .onAppear(perform: loadLikeState)
        .onLongPressGesture {
            showActionSheet = true
        }
        .confirmationDialog("Options", isPresented: $showActionSheet, titleVisibility: .hidden) {
            if isCurrentUserComment {
                Button("Delete", role: .destructive) {
                    deleteComment()
                }
            }
            Button("Report") {
                showReportSheet = true
            }
            Button("Cancel", role: .cancel) { }
        }
    }

    private var isCurrentUserComment: Bool {
        guard let currentUserId = authViewModel.user?.id, let authorId = authorId else { return false }
        return authorId.uuidString == currentUserId
    }

    private func deleteComment() {
        Task {
            do {
                guard let commentId = commentId else { return }
                switch parent {
                case .review:
                    try await ReviewCommentService.shared.deleteComment(commentId: commentId)
                case .discovery:
                    try await DiscoveryCommentService.shared.deleteComment(commentId: commentId)
                }
                await MainActor.run { onDelete() }
            } catch {
                print("Error deleting comment: \(error)")
            }
        }
    }

    private func toggleLike() {
        guard let commentId = commentId, !isLoadingLike else { return }
        isLoadingLike = true
        
        Task {
            do {
                let liked: Bool
                switch parent {
                case .review:
                    if isLiked {
                        try await ReviewCommentService.shared.unlikeComment(commentId)
                    } else {
                        try await ReviewCommentService.shared.likeComment(commentId)
                    }
                    liked = try await ReviewCommentService.shared.hasLikedComment(commentId) ?? false
                case .discovery:
                    if isLiked {
                        try await DiscoveryCommentService.shared.unlikeComment(commentId)
                    } else {
                        try await DiscoveryCommentService.shared.likeComment(commentId)
                    }
                    liked = try await DiscoveryCommentService.shared.hasLikedComment(commentId) ?? false
                }
                
                let count = try await getLikeCount()
                
                await MainActor.run {
                    self.isLiked = liked
                    self.likeCount = count
                    self.isLoadingLike = false
                }
            } catch {
                await MainActor.run { isLoadingLike = false }
            }
        }
    }
    
    private func getLikeCount() async throws -> Int {
        guard let commentId = commentId else { return 0 }
        switch parent {
        case .review:
            return try await ReviewCommentService.shared.getLikeCount(for: commentId) ?? 0
        case .discovery:
            return try await DiscoveryCommentService.shared.getLikeCount(for: commentId) ?? 0
        }
    }
    
    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    private func loadLikeState() {
        Task {
            do {
                guard let commentId = commentId else { return }
                let liked: Bool?
                let count: Int?
                
                switch parent {
                case .review:
                    async let likedResult = ReviewCommentService.shared.hasLikedComment(commentId)
                    async let countResult = ReviewCommentService.shared.getLikeCount(for: commentId)
                    let (isLikedResult, likeCountResult) = await (try likedResult, try countResult)
                    liked = isLikedResult
                    count = likeCountResult
                case .discovery:
                    async let likedResult = DiscoveryCommentService.shared.hasLikedComment(commentId)
                    async let countResult = DiscoveryCommentService.shared.getLikeCount(for: commentId)
                    let (isLikedResult, likeCountResult) = await (try likedResult, try countResult)
                    liked = isLikedResult
                    count = likeCountResult
                }
                
                await MainActor.run {
                    self.isLiked = liked ?? false
                    self.likeCount = count ?? 0
                }
            } catch {
                print("Error loading like state: \(error)")
            }
        }
    }
} 
