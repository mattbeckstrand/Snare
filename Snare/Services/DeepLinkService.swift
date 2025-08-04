import Foundation
import SwiftUI
import Supabase



// MARK: - Deep Link Types
enum DeepLinkType {
    case oauthCallback(String) // For existing OAuth flow
    
    var url: URL {
        switch self {
        case .oauthCallback(let code):
            var components = URLComponents()
            components.scheme = "snare"
            components.host = "callback"
            components.queryItems = [URLQueryItem(name: "code", value: code)]
            return components.url ?? URL(string: "snare://callback")!
        }
    }
}

// MARK: - Navigation Destination
enum NavigationDestination: Identifiable {
    case reviewDetail(reviewId: String)
    case discoveryDetail(discoveryId: String)
    case userProfile(userId: String)
    case commentDetail(commentId: UUID, parentId: String, parentType: TwitterCommentRow.ParentType)
    case songDetail(songId: String)
    case albumDetail(albumId: String)
    case artistDetail(artistName: String)
    case activityFeed
    case messages
    
    var id: String {
        switch self {
        case .reviewDetail(let reviewId): return "review-\(reviewId)"
        case .discoveryDetail(let discoveryId): return "discovery-\(discoveryId)"
        case .userProfile(let userId): return "profile-\(userId)"
        case .commentDetail(let commentId, _, _): return "comment-\(commentId.uuidString)"
        case .songDetail(let songId): return "song-\(songId)"
        case .albumDetail(let albumId): return "album-\(albumId)"
        case .artistDetail(let artistName): return "artist-\(artistName)"
        case .activityFeed: return "activity"
        case .messages: return "messages"
        }
    }
}



// MARK: - Deep Link Service
@MainActor
class DeepLinkService: ObservableObject {
    static let shared = DeepLinkService()
    
    // State for each navigation type
    @Published var activeReview: (String, Profile?)? = nil
    @Published var activeDiscovery: (String, Profile?)? = nil
    @Published var activeComment: (UUID, TwitterCommentRow.ParentType)? = nil
    @Published var activeProfileID: UUID? {
        didSet {
            if oldValue != activeProfileID {
                // Handle profile activation
            }
        }
    }
    
    // New property to handle profile navigation from within sheets
    @Published var pendingProfileNavigation: UUID? {
        didSet {
            if oldValue != pendingProfileNavigation {
                // This will be used to trigger navigation after sheet dismissal
            }
        }
    }
    
    // Flag to indicate if we're currently in a sheet context
    @Published var isInSheetContext: Bool = false
    
    // Property to trigger sheet dismissal
    @Published var shouldDismissCurrentSheet: Bool = false
    @Published var tappedProfileID: UUID? {
        didSet {
            if oldValue != tappedProfileID {
                // Handle profile tap
            }
        }
    }
    @Published var targetCommentId: UUID? {
        didSet {
            if oldValue != targetCommentId {
                // Handle comment targeting
            }
        }
    }
    
    // Password reset state
    @Published var shouldShowPasswordReset = false
    @Published var passwordResetTokens: [String: String]? {
        didSet {
            // Handle password reset token changes
        }
    }

    @Published var shouldNavigate = false
    @Published var shouldNavigateAfterDismissal = false
    
    private init() {}
    
    // MARK: - URL Handling
    
    func handleURL(_ url: URL) {
        
        if url.scheme == "snare" {
            if url.host == "callback" {
                // Handle OAuth callback (existing functionality)
                handleOAuthCallback(url: url)
            } else if url.host == "notification" {
                // Handle notification deep link
                handleNotificationURL(url)
            } else if url.host == "password-reset" {
                // Handle password reset deep link
                handlePasswordResetURL(url)
            } else {
                // Unknown host
            }
        } else {
            // Unknown scheme
        }
    }
    
    private func handleOAuthCallback(url: URL) {
        // Try to find the MusicPlatformAuthViewModel or handle OAuth callback
        // This is a placeholder - you may need to adjust based on your actual OAuth implementation
        
        // If you have a specific OAuth handler, call it here
        // For example: MusicPlatformAuthViewModel.shared.handleSpotifyCallback(url: url)
    }
    
    private func handleNotificationURL(_ url: URL) {
        
        // Parse query parameters
        let components = URLComponents(url: url, resolvingAgainstBaseURL: true)
        let queryItems = components?.queryItems ?? []
        
        // Get navigation target
        let target = queryItems.first(where: { $0.name == "target" })?.value ?? "unknown"
        
        // Parse navigation data
        var navigationData: [String: String] = [:]
        for item in queryItems {
            if item.name != "target" {
                navigationData[item.name] = item.value
            }
        }
        
        // Clear existing navigation state
        clearPendingNavigation()
        
        // Navigate based on target
        switch target {
        case "review_detail":
            // Handle both reviewId and review_id field names
            let reviewId = navigationData["reviewId"] ?? navigationData["review_id"]
            if let reviewId = reviewId, !reviewId.isEmpty {
                activeReview = (reviewId, nil)
                if let commentId = navigationData["commentId"] ?? navigationData["comment_id"] {
                    targetCommentId = UUID(uuidString: commentId)
                }
                // Navigating to review
            } else {
                // No valid review ID found for review navigation
            }
        case "discovery_detail":
            // Handle both discoveryId and discovery_id field names
            let discoveryId = navigationData["discoveryId"] ?? navigationData["discovery_id"]
            if let discoveryId = discoveryId, !discoveryId.isEmpty {
                activeDiscovery = (discoveryId, nil)
                if let commentId = navigationData["commentId"] ?? navigationData["comment_id"] {
                    targetCommentId = UUID(uuidString: commentId)
                }
                // Navigating to discovery
            } else {
                // No valid discovery ID found for discovery navigation
            }
        case "comment_detail":
            if let commentId = navigationData["commentId"],
               let parentId = navigationData["parentId"],
               let parentType = navigationData["parentType"] {
                navigateToCommentDetail(commentId: commentId, parentId: parentId, parentType: parentType)
                // Navigating to comment
            }
        case "user_profile":
            // Handle both userId and user_id field names for profile navigation
            let userId = navigationData["userId"] ?? navigationData["user_id"]
            if let userId = userId, !userId.isEmpty {
                if let profileId = UUID(uuidString: userId) {
                    navigateToProfile(userId: profileId)
                    // Navigating to user profile
                } else {
                    // Invalid user ID format
                }
            } else {
                // No valid user ID found for profile navigation
            }
        case "messages":
            // Navigate to messages - you may need to implement this based on your app structure
            break
        default:
            // Unknown navigation target
            break
        }
        
        shouldNavigate = true
    }
    
    private func handlePasswordResetURL(_ url: URL) {
        
        // Extract code from URL (Supabase PKCE flow)
        let urlComponents = URLComponents(url: url, resolvingAgainstBaseURL: false)
        
        // Check for direct tokens first (fallback)
        if let accessToken = urlComponents?.queryItems?.first(where: { $0.name == "access_token" })?.value,
           let refreshToken = urlComponents?.queryItems?.first(where: { $0.name == "refresh_token" })?.value {
            self.passwordResetTokens = ["access_token": accessToken, "refresh_token": refreshToken]
            self.shouldShowPasswordReset = true
            return
        }
        
        // Handle PKCE flow with code
        guard let code = urlComponents?.queryItems?.first(where: { $0.name == "code" })?.value else {
            return
        }
        
        // Exchange code for session
        Task {
            await exchangeCodeForSession(code: code)
        }
    }
    
    private func exchangeCodeForSession(code: String) async {
        do {
            // Use AuthService to exchange the code for a session
            let session = try await AuthService.shared.exchangeCodeForSession(code: code)
            
            await MainActor.run {
                // Store the tokens and trigger navigation
                self.passwordResetTokens = ["access_token": session.accessToken, "refresh_token": session.refreshToken]
                self.shouldShowPasswordReset = true
            }
            
        } catch {
            // Failed to exchange code for session
        }
    }
    

    
    // MARK: - Navigation Methods
    

    
    func navigateToNotification(_ deepLinkData: [String: Any]) {
        
        // Clear existing navigation state
        clearPendingNavigation()
        
        // Parse notification data and navigate accordingly
        guard let type = deepLinkData["type"] as? String,
              let navigationTarget = deepLinkData["navigation_target"] as? String else {
            return
        }
        
        switch navigationTarget {
        case "review_detail":
            // Handle likes, comments, and reposts of reviews
            let reviewId = deepLinkData["review_id"] as? String ?? deepLinkData["reviewId"] as? String
            if let reviewId = reviewId, !reviewId.isEmpty {
                activeReview = (reviewId, nil)
                // For comments, also set the target comment ID
                if type == "comment", let commentId = deepLinkData["content_id"] as? String {
                    targetCommentId = UUID(uuidString: commentId)
                }
                // Navigating to review
            } else {
                // No valid review ID found for review navigation
            }
        case "discovery_detail":
            // Handle likes, comments, and reposts of discoveries
            let discoveryId = deepLinkData["discovery_id"] as? String ?? deepLinkData["discoveryId"] as? String
            if let discoveryId = discoveryId, !discoveryId.isEmpty {
                activeDiscovery = (discoveryId, nil)
                // For comments, also set the target comment ID
                if type == "comment", let commentId = deepLinkData["content_id"] as? String {
                    targetCommentId = UUID(uuidString: commentId)
                }
                // Navigating to discovery
            } else {
                // No valid discovery ID found for discovery navigation
            }
        case "comment_detail":
            // Handle mentions in comments
            if let commentId = deepLinkData["content_id"] as? String {
                // For mentions, we need to determine the parent type and ID
                let contentType = deepLinkData["content_type"] as? String ?? ""
                let parentId = deepLinkData["content_id"] as? String ?? ""
                
                if contentType.contains("review") {
                    // Mention in a review comment
                    navigateToCommentDetail(commentId: commentId, parentId: parentId, parentType: "review")
                } else if contentType.contains("discovery") {
                    // Mention in a discovery comment
                    navigateToCommentDetail(commentId: commentId, parentId: parentId, parentType: "discovery")
                } else {
                    // Fallback to review
                    navigateToCommentDetail(commentId: commentId, parentId: parentId, parentType: "review")
                }
                // Navigating to comment
            }
        case "user_profile":
            // Handle follow notifications - check multiple field names for user ID
            let actorId = deepLinkData["actor_id"] as? String ?? deepLinkData["user_id"] as? String ?? deepLinkData["follower_id"] as? String
            if let actorId = actorId, !actorId.isEmpty {
                if let userId = UUID(uuidString: actorId) {
                    navigateToProfile(userId: userId)
                    // Navigating to user profile
                } else {
                    // Invalid user ID format
                }
            } else {
                // No valid user ID found for profile navigation
            }
        default:
            // Unknown navigation target
            break
        }
        
        shouldNavigate = true
    }
    
    // MARK: - Navigation Control
    
    func clearPendingNavigation() {
        activeReview = nil
        activeDiscovery = nil
        activeComment = nil
        activeProfileID = nil
        pendingProfileNavigation = nil
        shouldDismissCurrentSheet = false
        // Don't clear targetCommentId here - let the detail views handle it when the sheet is dismissed
        shouldNavigate = false
    }
    
    /// Navigate to a user profile, handling sheet presentation conflicts
    func navigateToProfile(userId: UUID) {
        
        if isInSheetContext {
            // We're in a sheet, trigger dismissal first
            pendingProfileNavigation = userId
            shouldDismissCurrentSheet = true
        } else {
            // We're not in a sheet, use direct navigation
            activeProfileID = userId
            // Not in sheet context - set activeProfileID
        }
    }
    
    /// Completely reset all deep link state to prevent any stale navigation
    func resetAllState() {
        activeReview = nil
        activeDiscovery = nil
        activeComment = nil
        activeProfileID = nil
        pendingProfileNavigation = nil
        shouldDismissCurrentSheet = false
        targetCommentId = nil
        shouldNavigate = false
        shouldNavigateAfterDismissal = false
        
        // Clear any persisted deep link state
        UserDefaults.standard.removeObject(forKey: "pendingDeepLinkData")
    }
    
    /// Validate that a profile exists before attempting navigation
    func validateProfileExists(_ profileId: UUID) async -> Bool {
        print("🔗 DeepLinkService: Validating profile exists for: \(profileId)")
        do {
            let response: [Profile] = try await SupabaseService.shared.client
                .from("profiles")
                .select()
                .eq("id", value: profileId.uuidString)
                .limit(1)
                .execute()
                .value
            
            let exists = !response.isEmpty
            print("🔗 DeepLinkService: Profile validation result: \(exists)")
            return exists
        } catch {
            print("🔗 DeepLinkService: Error validating profile: \(error)")
            // If we can't validate due to network issues, assume the profile exists
            // This prevents navigation from failing due to temporary network issues
            return true
        }
    }
    
    /// Handle navigation completion and cleanup
    func handleNavigationCompletion() {
        // Reset navigation state after a delay to allow the navigation to complete
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            self.resetAllState()
        }
    }
    
    // MARK: - State Persistence for App Termination
    
    /// Persist deep link state when app is about to terminate
    func persistDeepLinkState() {
        var stateData: [String: Any] = [:]
        
        if let (reviewId, _) = activeReview {
            stateData["activeReview"] = reviewId
        }
        
        if let (discoveryId, _) = activeDiscovery {
            stateData["activeDiscovery"] = discoveryId
        }
        
        if let (commentId, parentType) = activeComment {
            stateData["activeCommentId"] = commentId.uuidString
            switch parentType {
            case .review(let id):
                stateData["activeCommentParentType"] = "review"
                stateData["activeCommentParentId"] = id
            case .discovery(let id):
                stateData["activeCommentParentType"] = "discovery"
                stateData["activeCommentParentId"] = id
            }
        }
        
        if let profileId = activeProfileID {
            stateData["activeProfileID"] = profileId.uuidString
        }
        
        if let commentId = targetCommentId {
            stateData["targetCommentId"] = commentId.uuidString
        }
        
        stateData["shouldNavigate"] = shouldNavigate
        
        UserDefaults.standard.set(stateData, forKey: "pendingDeepLinkData")
    }
    
    /// Restore deep link state when app is relaunched
    func restoreDeepLinkState() {
        guard let stateData = UserDefaults.standard.dictionary(forKey: "pendingDeepLinkData") else {
            return
        }
        
        if let reviewId = stateData["activeReview"] as? String {
            activeReview = (reviewId, nil)
        }
        
        if let discoveryId = stateData["activeDiscovery"] as? String {
            activeDiscovery = (discoveryId, nil)
        }
        
        if let commentIdString = stateData["activeCommentId"] as? String,
           let commentId = UUID(uuidString: commentIdString),
           let parentTypeString = stateData["activeCommentParentType"] as? String,
           let parentId = stateData["activeCommentParentId"] as? String {
            // Reconstruct parent type based on stored data
            let parentType: TwitterCommentRow.ParentType = parentTypeString == "discovery" ? 
                .discovery(id: parentId) : .review(id: parentId)
            activeComment = (commentId, parentType)
        }
        
        if let profileIdString = stateData["activeProfileID"] as? String,
           let profileId = UUID(uuidString: profileIdString) {
            activeProfileID = profileId
        }
        
        if let commentIdString = stateData["targetCommentId"] as? String,
           let commentId = UUID(uuidString: commentIdString) {
            targetCommentId = commentId
        }
        
        shouldNavigate = stateData["shouldNavigate"] as? Bool ?? false
        
        // Clear the persisted state after restoring
        UserDefaults.standard.removeObject(forKey: "pendingDeepLinkData")
    }
    
    // MARK: - Testing Utilities
    
    /// Navigate to comment detail
    private func navigateToCommentDetail(commentId: String, parentId: String, parentType: String) {
        // Convert string IDs to UUIDs
        guard let commentUUID = UUID(uuidString: commentId) else { 
            return 
        }
        
        // Determine parent type
        let parentTypeEnum: TwitterCommentRow.ParentType = parentType == "discovery" ? .discovery(id: parentId) : .review(id: parentId)
        
        // Set up comment detail navigation
        activeComment = (commentUUID, parentTypeEnum)
        shouldNavigate = true
    }
    

    
    /// Verify that all interactive elements are working properly after deep link navigation
    func verifyInteractiveElements() {
        // Removed the refreshReviewData notification as it was causing random reviews to appear
        // The views should handle their own data loading without this global notification
    }
    
    /// Test database queries directly to help debug data loading issues
    func testDatabaseQueries() async {
        
        // Test reviews table
        do {
            let reviews: [UserFavorite] = try await SupabaseService.shared.client.database
                .from("reviews")
                .select("*, user:profiles(*)")
                .limit(1)
                .execute()
                .value
        } catch {
        }
        
        // Test discoveries table
        do {
            let discoveries: [Discovery] = try await SupabaseService.shared.client.database
                .from("discoveries")
                .select("*, user:profiles(*)")
                .limit(1)
                .execute()
                .value
        } catch {
        }
        
        // Test review_comments table
        do {
            let comments: [ReviewComment] = try await SupabaseService.shared.client.database
                .from("review_comments")
                .select("*, author:profiles(*)")
                .limit(1)
                .execute()
                .value
        } catch {
        }
        
        // Test discovery_comments table
        do {
            let comments: [DiscoveryComment] = try await SupabaseService.shared.client.database
                .from("discovery_comments")
                .select("*, author:profiles(*)")
                .limit(1)
                .execute()
                .value
        } catch {
        }
    }
}

// MARK: - URL Extension
extension URL {
    var isDeepLink: Bool {
        return scheme == "snare"
    }
    
    var isNotificationDeepLink: Bool {
        return scheme == "snare" && host == "notification"
    }
    
    var isOAuthCallback: Bool {
        return scheme == "snare" && host == "callback"
    }
} 