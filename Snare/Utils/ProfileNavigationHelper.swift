import SwiftUI
import UIKit

enum ProfileShareHelper {
    static func presentShareSheet(userId: String, username: String?) {
        let profileUrl = "https://snaremusic.app/user/\(userId)"
        let shareText = "Check out @\(username ?? "this user")'s music profile on Snare!"

        let activityVC = UIActivityViewController(
            activityItems: [shareText, profileUrl],
            applicationActivities: nil
        )

        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(activityVC, animated: true)
        }
    }
}

struct ProfileNavigationHelper {
    
    /// Creates the appropriate profile view based on whether the user is viewing their own profile or someone else's
    /// - Parameters:
    ///   - userID: The UUID of the user whose profile to show
    ///   - currentUserID: The UUID of the current logged-in user (optional)
    ///   - showCustomNavBar: Whether to show the custom navigation bar (default: true)
    /// - Returns: A view that shows either the unified profile or falls back to the old system
    @MainActor
    static func profileView(for userID: UUID, currentUserID: UUID? = nil, showCustomNavBar: Bool = true) -> some View {
        let isCurrentUser = currentUserID == userID
        
        if isCurrentUser {
            return AnyView(ProfileView(homeViewModel: HomeViewModelFactory.create()))
        } else {
            return AnyView(UserProfileView(userID: userID, showCustomNavBar: showCustomNavBar))
        }
    }
    
    /// Convenience method that automatically determines if it's the current user
    /// - Parameters:
    ///   - userID: The UUID of the user whose profile to show
    ///   - showCustomNavBar: Whether to show the custom navigation bar (default: true)
    /// - Returns: A view that shows the appropriate profile
    static func profileView(for userID: UUID, showCustomNavBar: Bool = true) -> some View {
        // We'll need to get the current user ID from the auth service
        // For now, we'll assume it's not the current user and let the view handle it
        return AnyView(UserProfileView(userID: userID, showCustomNavBar: showCustomNavBar))
    }
    
    /// Creates a profile view specifically for the current user
    /// - Parameter userID: The UUID of the current user
    /// - Returns: A view configured for the current user's profile
    @MainActor
    static func currentUserProfileView(userID: UUID) -> some View {
        return ProfileView(homeViewModel: HomeViewModelFactory.create())
    }
}

// MARK: - Navigation Extensions
extension View {
    /// Helper method to navigate to a profile
    /// - Parameters:
    ///   - userID: The UUID of the user whose profile to show
    ///   - currentUserID: The UUID of the current logged-in user (optional)
    /// - Returns: A NavigationLink to the appropriate profile view
    func navigateToProfile(userID: UUID, currentUserID: UUID? = nil) -> some View {
        NavigationLink(destination: ProfileNavigationHelper.profileView(for: userID, currentUserID: currentUserID)) {
            self
        }
    }
} 
