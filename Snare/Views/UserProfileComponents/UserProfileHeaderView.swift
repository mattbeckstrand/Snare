import SwiftUI

// MARK: - User Profile Header (matches ProfileHeaderView exactly)
struct UserProfileHeaderView: View {
    let user: Profile
    @ObservedObject var viewModel: UserProfileViewModel
    let userID: UUID
    @Binding var activeSheet: UserProfileView.ActiveSheet?
    @EnvironmentObject var authViewModel: AuthViewModel
    let isUserBlocked: Bool
    let onBlockAction: () -> Void
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Profile image and name/username - Twitter style layout
            HStack(alignment: .top, spacing: 16) {
                // Profile image
                profileImage
                    .environmentObject(viewModel)
                    .environmentObject(authViewModel)
                    .onChange(of: user.avatarURL) { _, newAvatarUrl in
                        // Aggressively preload avatar when it changes
                        if let newAvatarUrl = newAvatarUrl, !newAvatarUrl.isEmpty {

                        }
                    }
                
                VStack(alignment: .leading, spacing: 2) {
                    // Display name and username
                    VStack(alignment: .leading, spacing: 2) {
                        Text(user.displayName ?? user.username ?? "Unknown")
                            .appTextStyle(.sectionTitle)
                            .appForeground(AppColors.primary)
                        
                        if let username = user.username {
                            Text("@\(username)")
                                .appTextStyle(.secondary)
                                .foregroundColor(.gray)
                        }
                    }
                }
                
                Spacer()
                
                // Follow/Unfollow button or Share Profile button
                if viewModel.relationshipStatus != .isSelf {
                    relationshipButton
                } else {
                    shareProfileButton
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            
            // Bio and website links - below profile pic, left aligned
            VStack(alignment: .leading, spacing: 4) {
                // Bio
                if let bio = user.bio, !bio.isEmpty {
                    Text(bio)
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .lineLimit(nil)
                        .multilineTextAlignment(.leading)
                        .redacted(reason: viewModel.isLoading ? .placeholder : [])
                } else if viewModel.isLoading {
                    Text("Loading bio information...")
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .redacted(reason: .placeholder)
                }
                
                // Website links
                if let websiteLinks = user.website_links, !websiteLinks.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(websiteLinks.prefix(1), id: \.self) { website in
                            let displayText = website.hasPrefix("http") ? 
                                String(website.dropFirst(website.hasPrefix("https://") ? 8 : 7)) : website
                            let urlString = website.hasPrefix("http") ? website : "https://\(website)"
                            if let url = URL(string: urlString) {
                                Link(destination: url) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "link")
                                            .appTextStyle(.caption)
                                            .foregroundColor(.blue)
                                        Text(displayText)
                                            .appTextStyle(.secondary)
                                            .foregroundColor(.blue)
                                    }
                                }
                            } else {
                                HStack(spacing: 4) {
                                    Image(systemName: "link")
                                        .appTextStyle(.caption)
                                        .foregroundColor(.blue)
                                    Text(displayText)
                                        .appTextStyle(.secondary)
                                        .foregroundColor(.blue)
                                }
                            }
                        }
                    }
                }

                // Ratings histogram (between bio and followers/following)
                if otherUserRatingsSummary.totalRatings > 0 {
                    RatingHistogramView(
                        averageRating: otherUserRatingsSummary.average,
                        totalRatings: otherUserRatingsSummary.totalRatings,
                        ratingDistribution: otherUserRatingsSummary.distribution
                    )
                    .padding(.top, 8)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
        }
    }

    // MARK: - Ratings Summary for other user
    private var otherUserRatingsSummary: (average: Double, totalRatings: Int, distribution: [Double: Int]) {
        let favorites = viewModel.userFavorites
        let ratings: [Double] = favorites.compactMap { $0.rating }.filter { $0 > 0 }
        let total = ratings.count
        guard total > 0 else { return (0, 0, [:]) }

        let average = ratings.reduce(0, +) / Double(total)
        var distribution: [Double: Int] = [:]
        for value in ratings {
            var bucket = (value * 2.0).rounded() / 2.0
            if bucket < 0.5 { bucket = 0.5 }
            if bucket > 5.0 { bucket = 5.0 }
            distribution[bucket, default: 0] += 1
        }
        for step in stride(from: 0.5, through: 5.0, by: 0.5) {
            if distribution[step] == nil { distribution[step] = 0 }
        }
        return (average, total, distribution)
    }
    
    @ViewBuilder
    private var relationshipButton: some View {
        let status = viewModel.relationshipStatus
        
        if status == .hasPendingRequest {
            // Show accept/decline buttons for pending follow requests
            HStack(spacing: 8) {
                Button(action: handleAcceptFollowRequest) {
                    Text("Accept")
                        .appTextStyle(.secondary)
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color.green)
                        )
                }
                
                Button(action: handleDeclineFollowRequest) {
                    Text("Decline")
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(.systemGray5))
                        )
                }
            }
        } else if status == .notFollowing, !(viewModel.user?.privacy_settings?.allow_follow_requests ?? true) {
            // User does not allow follow requests
            Text("Not Accepting Requests")
                .appTextStyle(.secondary)
                .foregroundColor(.primary)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(.systemGray6))
                )
        } else {
            // Regular follow/unfollow/pending button
            Button(action: {
                handleRelationshipAction(for: status)
            }) {
                Text(relationshipButtonText(for: status))
                    .appTextStyle(.secondary)
                    .foregroundColor(relationshipButtonForegroundColor(for: status))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(relationshipButtonBackgroundColor(for: status))
                    )
            }
        }
    }
    
    @ViewBuilder
    private var shareProfileButton: some View {
        Button(action: {
            shareProfile()
        }) {
            Text("Share Profile")
                .appTextStyle(.secondary)
                .foregroundColor(.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(.systemGray6))
                )
        }
    }
    
    // MARK: - Profile Image
    private var profileImage: some View {
        ProfileAvatar(
            avatarUrl: user.avatarURL,
            size: 72,
            enablePreview: true,
            allowEdit: false,
            showNewMusicIndicator: false,
            userId: user.id,
            isCurrentUser: false
        )
    }
    
    private func handleRelationshipAction(for status: RelationshipStatus) {
        Task {
            switch status {
            case .notFollowing:
                await viewModel.followUser(targetUserID: userID)
            case .following, .pending:
                await viewModel.unfollowUser(targetUserID: userID)
            case .isSelf, .hasPendingRequest:
                break // No action
            }
        }
    }
    
    private func handleAcceptFollowRequest() {
        Task {
            do {
                try await RelationshipService.shared.acceptFollowRequest(from: userID)
                // Refresh the relationship status
                await viewModel.loadRelationshipStatus(for: userID)
            } catch {
                // Error accepting follow request
            }
        }
    }
    
    private func handleDeclineFollowRequest() {
        Task {
            do {
                try await RelationshipService.shared.declineFollowRequest(from: userID)
                // Refresh the relationship status
                await viewModel.loadRelationshipStatus(for: userID)
            } catch {
                // Error declining follow request
            }
        }
    }
    
    private func relationshipButtonText(for status: RelationshipStatus) -> String {
        switch status {
        case .notFollowing: return "Follow"
        case .following: return "Following"
        case .pending: return "Pending"
        case .isSelf: return ""
        case .hasPendingRequest: return "Pending"
        }
    }
    
    private func relationshipButtonBackgroundColor(for status: RelationshipStatus) -> Color {
        switch status {
        case .notFollowing: return .blue
        case .following, .pending: return Color(.systemGray6)
        case .isSelf: return .clear
        case .hasPendingRequest: return Color(.systemGray6)
        }
    }
    
    private func relationshipButtonForegroundColor(for status: RelationshipStatus) -> Color {
        switch status {
        case .notFollowing: return .white
        case .following, .pending: return .primary
        case .isSelf: return .clear
        case .hasPendingRequest: return .primary
        }
    }
    
    private func shareProfile() {
        ProfileShareHelper.presentShareSheet(userId: user.id, username: user.username)
    }
}

