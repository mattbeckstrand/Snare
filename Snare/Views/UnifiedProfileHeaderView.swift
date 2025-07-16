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
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.black)
                        
                        if let username = user.username {
                            Text("@\(username)")
                                .font(.system(size: 15, weight: .regular))
                                .foregroundColor(.gray)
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
            VStack(alignment: .leading, spacing: 8) {
                // Bio
                if let bio = user.bio, !bio.isEmpty {
                    Text(bio)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(.black)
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
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(.blue)
                                        Text(displayText)
                                            .font(.system(size: 15, weight: .regular))
                                            .foregroundColor(.blue)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }
    
    // MARK: - Profile Image
    private var profileImage: some View {
        Group {
            if let avatarURLString = user.avatarURL,
               let avatarURL = URL(string: avatarURLString) {
                AsyncImage(url: avatarURL) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                            .frame(width: 72, height: 72)
                            .background(Color(.systemGray6))
                            .clipShape(Circle())
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 72, height: 72)
                            .clipShape(Circle())
                    case .failure:
                        Image(systemName: "person.circle.fill")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .foregroundColor(.gray)
                            .frame(width: 72, height: 72)
                    @unknown default:
                        Image(systemName: "person.circle.fill")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .foregroundColor(.gray)
                            .frame(width: 72, height: 72)
                    }
                }
            } else {
                Image(systemName: "person.circle.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(.gray)
                    .frame(width: 72, height: 72)
            }
        }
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
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.black)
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
                }
            }
        }) {
            HStack(spacing: 6) {
                Image(systemName: followButtonIcon)
                    .font(.system(size: 14, weight: .medium))
                Text(followButtonText)
                    .font(.system(size: 14, weight: .semibold))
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
        }
    }
    
    private var followButtonTextColor: Color {
        switch userProfileViewModel.relationshipStatus {
        case .notFollowing:
            return .white
        case .following, .pending, .isSelf:
            return .black
        }
    }
    
    private var followButtonBackgroundColor: Color {
        switch userProfileViewModel.relationshipStatus {
        case .notFollowing:
            return .blue
        case .following, .pending, .isSelf:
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