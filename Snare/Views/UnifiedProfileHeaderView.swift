import SwiftUI

struct UnifiedProfileHeaderView: View {
    let user: Profile
    let isCurrentUser: Bool
    @ObservedObject var viewModel: ProfileViewModel
    @ObservedObject var userProfileViewModel: UserProfileViewModel
    @Binding var activeSheet: UnifiedProfileView.ActiveSheet?
    let userID: UUID
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Profile image and name/username - Twitter style layout
            HStack(alignment: .top, spacing: 16) {
                // Profile image
                profileImage
                    .frame(width: 72, height: 72)
                    .clipShape(Circle())
                
                VStack(alignment: .leading, spacing: 2) {
                    // Display name and username
                    VStack(alignment: .leading, spacing: 2) {
                        Text(user.displayName ?? user.username ?? "Unknown")
                            .appTextStyle(.sectionTitle)
                            .appForeground(AppColors.primary)
                        
                        if let username = user.username {
                            Text("@\(username)")
                                .appTextStyle(.secondary)
                                .appForeground(AppColors.secondary)
                        }
                    }
                }
                
                Spacer()
                
                // Right side action button
                rightActionButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            
            // Bio and website links - below profile pic, left aligned
            VStack(alignment: .leading, spacing: 4) {
                // Bio
                if let bio = user.bio, !bio.isEmpty {
                    Text(bio)
                        .appTextStyle(.body)
                        .appForeground(AppColors.primary)
                        .lineLimit(nil)
                        .multilineTextAlignment(.leading)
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
                                            .appForeground(AppColors.accent)
                                        Text(displayText)
                                            .appTextStyle(.body)
                                            .appForeground(AppColors.accent)
                                    }
                                }
                            }
                        }
                    }
                }

                // Ratings histogram (between bio and followers/following)
                if ratingsSummary.totalRatings > 0 {
                    RatingHistogramView(
                        averageRating: ratingsSummary.average,
                        totalRatings: ratingsSummary.totalRatings,
                        ratingDistribution: ratingsSummary.distribution
                    )
                    .padding(.top, 8)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }

    // MARK: - Ratings Summary
    private var ratingsSummary: (average: Double, totalRatings: Int, distribution: [Double: Int]) {
        let favorites: [UserFavorite] = isCurrentUser ? viewModel.userFavorites : userProfileViewModel.userFavorites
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
    
    // MARK: - Profile Image
    private var profileImage: some View {
        ProfileAvatar(avatarUrl: user.avatarURL, size: 72, enablePreview: true, allowEdit: isCurrentUser)
            .environmentObject(viewModel)
            .environmentObject(authViewModel)
    }
    
    // MARK: - Right Action Button
    private var rightActionButton: some View {
        Group {
            if isCurrentUser {
                // Share profile button for current user
                Button(action: {
                    shareProfile()
                }) {
                    Text("Share Profile")
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(.systemGray6))
                        )
                }
            } else {
                // Follow/Unfollow button for friends
                followButton
            }
        }
    }
    
    // MARK: - Follow Button
    private var followButton: some View {
        Button(action: {
            Task {
                switch userProfileViewModel.relationshipStatus {
                case .notFollowing:
                    await userProfileViewModel.followUser(targetUserID: userID)
                case .following:
                    await userProfileViewModel.unfollowUser(targetUserID: userID)
                case .pending:
                    // Could implement cancel follow request here
                    break
                case .isSelf:
                    // Should not happen in friend profile context
                    break
                case .hasPendingRequest:
                    // Could implement cancel follow request here
                    break
                }
            }
        }) {
            HStack(spacing: 6) {
                Image(systemName: followButtonIcon)
                    .appTextStyle(.caption)
                Text(followButtonText)
                    .appTextStyle(.secondary)
            }
            .foregroundColor(followButtonTextColor)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(followButtonBackgroundColor)
            .cornerRadius(16)
        }
    }
    
    // MARK: - Follow Button Properties
    private var followButtonText: String {
        switch userProfileViewModel.relationshipStatus {
        case .notFollowing:
            return "Follow"
        case .following:
            return "Following"
        case .pending:
            return "Requested"
        case .isSelf:
            return "Edit Profile"
        case .hasPendingRequest:
            return "Requested"
        }
    }
    
    private var followButtonIcon: String {
        switch userProfileViewModel.relationshipStatus {
        case .notFollowing:
            return "person.badge.plus"
        case .following:
            return "person.badge.checkmark"
        case .pending:
            return "person.badge.clock"
        case .isSelf:
            return "pencil"
        case .hasPendingRequest:
            return "person.badge.clock"
        }
    }
    
    private var followButtonTextColor: Color {
        switch userProfileViewModel.relationshipStatus {
        case .notFollowing:
            return .white
        case .following, .pending, .isSelf, .hasPendingRequest:
            return .black
        }
    }
    
    private var followButtonBackgroundColor: Color {
        switch userProfileViewModel.relationshipStatus {
        case .notFollowing:
            return .blue
        case .following, .pending, .isSelf, .hasPendingRequest:
            return Color(.systemGray6)
        }
    }
    
    // MARK: - Helper Methods
    private func shareProfile() {
        let shareText = "Check out \(user.displayName ?? user.username ?? "this user")'s profile on Snare!"
        
        let activityViewController = UIActivityViewController(
            activityItems: [shareText],
            applicationActivities: nil
        )
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(activityViewController, animated: true)
        }
    }
} 