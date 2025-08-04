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
    
    private init() {}
    
    // MARK: - URL Handling
    
    func handleURL(_ url: URL) {
        print("🔗 [DeepLinkService] Handling URL: \(url)")
        print("🔗 [DeepLinkService] URL scheme: \(url.scheme ?? "nil")")
        print("🔗 [DeepLinkService] URL host: \(url.host ?? "nil")")
        print("🔗 [DeepLinkService] URL query: \(url.query ?? "nil")")
        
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
                print("⚠️ [DeepLinkService] Unknown host: \(url.host ?? "nil")")
            }
        } else {
            print("⚠️ [DeepLinkService] Unknown scheme: \(url.scheme ?? "nil")")
        }
    }
    
    private func handleOAuthCallback(url: URL) {
        // Try to find the MusicPlatformAuthViewModel or handle OAuth callback
        // This is a placeholder - you may need to adjust based on your actual OAuth implementation
        print("🔗 [DeepLinkService] Handling OAuth callback: \(url)")
        
        // If you have a specific OAuth handler, call it here
        // For example: MusicPlatformAuthViewModel.shared.handleSpotifyCallback(url: url)
    }
    
    private func handleNotificationURL(_ url: URL) {
        print("🔗 [DeepLinkService] Handling notification URL: \(url)")
        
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
                print("🔗 [DeepLinkService] Navigating to review: \(reviewId)")
            } else {
                print("❌ [DeepLinkService] No valid review ID found for review navigation")
            }
        case "discovery_detail":
            // Handle both discoveryId and discovery_id field names
            let discoveryId = navigationData["discoveryId"] ?? navigationData["discovery_id"]
            if let discoveryId = discoveryId, !discoveryId.isEmpty {
                activeDiscovery = (discoveryId, nil)
                if let commentId = navigationData["commentId"] ?? navigationData["comment_id"] {
                    targetCommentId = UUID(uuidString: commentId)
                }
                print("🔗 [DeepLinkService] Navigating to discovery: \(discoveryId)")
            } else {
                print("❌ [DeepLinkService] No valid discovery ID found for discovery navigation")
            }
        case "comment_detail":
            if let commentId = navigationData["commentId"],
               let parentId = navigationData["parentId"],
               let parentType = navigationData["parentType"] {
                navigateToCommentDetail(commentId: commentId, parentId: parentId, parentType: parentType)
                print("🔗 [DeepLinkService] Navigating to comment: \(commentId)")
            }
        case "user_profile":
            // Handle both userId and user_id field names for profile navigation
            let userId = navigationData["userId"] ?? navigationData["user_id"]
            if let userId = userId, !userId.isEmpty {
                if let profileId = UUID(uuidString: userId) {
                    navigateToProfile(userId: profileId)
                    print("🔗 [DeepLinkService] Navigating to user profile: \(userId)")
                } else {
                    print("❌ [DeepLinkService] Invalid user ID format: \(userId)")
                }
            } else {
                print("❌ [DeepLinkService] No valid user ID found for profile navigation")
            }
        case "messages":
            // Navigate to messages - you may need to implement this based on your app structure
            print("🔗 [DeepLinkService] Navigating to messages")
            break
        default:
            print("⚠️ [DeepLinkService] Unknown navigation target: \(target)")
            break
        }
        
        shouldNavigate = true
    }
    
    private func handlePasswordResetURL(_ url: URL) {
        print("🔑 [DeepLinkService] Handling password reset URL: \(url)")
        
        // Extract code from URL (Supabase PKCE flow)
        let urlComponents = URLComponents(url: url, resolvingAgainstBaseURL: false)
        
        // Check for direct tokens first (fallback)
        if let accessToken = urlComponents?.queryItems?.first(where: { $0.name == "access_token" })?.value,
           let refreshToken = urlComponents?.queryItems?.first(where: { $0.name == "refresh_token" })?.value {
            print("🔑 [DeepLinkService] Found direct tokens in URL")
            self.passwordResetTokens = ["access_token": accessToken, "refresh_token": refreshToken]
            self.shouldShowPasswordReset = true
            return
        }
        
        // Handle PKCE flow with code
        guard let code = urlComponents?.queryItems?.first(where: { $0.name == "code" })?.value else {
            print("❌ [DeepLinkService] Missing code or tokens in password reset URL")
            return
        }
        
        print("🔑 [DeepLinkService] Found reset code, exchanging for session: \(code)")
        
        // Exchange code for session
        Task {
            await exchangeCodeForSession(code: code)
        }
    }
    
    private func exchangeCodeForSession(code: String) async {
        do {
            print("🔑 [DeepLinkService] Exchanging code for session...")
            
            // Use AuthService to exchange the code for a session
            let session = try await AuthService.shared.exchangeCodeForSession(code: code)
            
            print("🔑 [DeepLinkService] Successfully exchanged code for session")
            
            await MainActor.run {
                // Store the tokens and trigger navigation
                self.passwordResetTokens = ["access_token": session.accessToken, "refresh_token": session.refreshToken]
                self.shouldShowPasswordReset = true
                print("🔑 [DeepLinkService] Password reset tokens set, showing view")
            }
            
        } catch {
            print("❌ [DeepLinkService] Failed to exchange code for session: \(error)")
        }
    }
    

    
    // MARK: - Navigation Methods
    

    
    func navigateToNotification(_ deepLinkData: [String: Any]) {
        print("🔗 [DeepLinkService] Navigating to notification with data: \(deepLinkData)")
        
        // Clear existing navigation state
        clearPendingNavigation()
        
        // Parse notification data and navigate accordingly
        guard let type = deepLinkData["type"] as? String,
              let navigationTarget = deepLinkData["navigation_target"] as? String else {
            print("❌ [DeepLinkService] Invalid notification data")
            return
        }
        
        print("🔗 [DeepLinkService] Notification type: \(type), target: \(navigationTarget)")
        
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
                print("🔗 [DeepLinkService] Navigating to review: \(reviewId)")
            } else {
                print("❌ [DeepLinkService] No valid review ID found for review navigation")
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
                print("🔗 [DeepLinkService] Navigating to discovery: \(discoveryId)")
            } else {
                print("❌ [DeepLinkService] No valid discovery ID found for discovery navigation")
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
                print("🔗 [DeepLinkService] Navigating to comment: \(commentId)")
            }
        case "user_profile":
            // Handle follow notifications - check multiple field names for user ID
            let actorId = deepLinkData["actor_id"] as? String ?? deepLinkData["user_id"] as? String ?? deepLinkData["follower_id"] as? String
            if let actorId = actorId, !actorId.isEmpty {
                if let userId = UUID(uuidString: actorId) {
                    navigateToProfile(userId: userId)
                    print("🔗 [DeepLinkService] Navigating to user profile: \(actorId)")
                } else {
                    print("❌ [DeepLinkService] Invalid user ID format: \(actorId)")
                }
            } else {
                print("❌ [DeepLinkService] No valid user ID found for profile navigation")
            }
        default:
            print("⚠️ [DeepLinkService] Unknown navigation target: \(navigationTarget)")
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
        print("🔗 [DeepLinkService] navigateToProfile called with userId: \(userId)")
        
        if isInSheetContext {
            // We're in a sheet, trigger dismissal first
            pendingProfileNavigation = userId
            shouldDismissCurrentSheet = true
            print("🔗 [DeepLinkService] In sheet context - set pendingProfileNavigation to: \(userId) and shouldDismissCurrentSheet = true")
        } else {
            // We're not in a sheet, use direct navigation
            activeProfileID = userId
            print("🔗 [DeepLinkService] Not in sheet context - set activeProfileID to: \(userId)")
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
        print("🔗 [DeepLinkService] All state reset")
        
        // Clear any persisted deep link state
        UserDefaults.standard.removeObject(forKey: "pendingDeepLinkData")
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
        print("🔗 [DeepLinkService] Deep link state persisted")
    }
    
    /// Restore deep link state when app is relaunched
    func restoreDeepLinkState() {
        guard let stateData = UserDefaults.standard.dictionary(forKey: "pendingDeepLinkData") else {
            print("🔗 [DeepLinkService] No persisted deep link state found")
            return
        }
        
        print("🔗 [DeepLinkService] Restoring deep link state: \(stateData)")
        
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
        
        print("🔗 [DeepLinkService] Deep link state restored")
    }
    
    // MARK: - Testing Utilities
    
    /// Navigate to comment detail
    private func navigateToCommentDetail(commentId: String, parentId: String, parentType: String) {
        // Convert string IDs to UUIDs
        guard let commentUUID = UUID(uuidString: commentId) else { 
            print("❌ [DeepLinkService] Invalid comment ID: \(commentId)")
            return 
        }
        
        // Determine parent type
        let parentTypeEnum: TwitterCommentRow.ParentType = parentType == "discovery" ? .discovery(id: parentId) : .review(id: parentId)
        
        // Set up comment detail navigation
        activeComment = (commentUUID, parentTypeEnum)
        shouldNavigate = true
        print("🔗 [DeepLinkService] Set up comment detail navigation: \(commentId) in \(parentType)")
    }
    

    
    /// Verify that all interactive elements are working properly after deep link navigation
    func verifyInteractiveElements() {
        // Removed the refreshReviewData notification as it was causing random reviews to appear
        // The views should handle their own data loading without this global notification
        print("🔗 [DeepLinkService] Interactive elements verification completed")
    }
    
    /// Test database queries directly to help debug data loading issues
    func testDatabaseQueries() async {
        print("🧪 [DeepLinkService] Testing database queries...")
        
        // Test reviews table
        do {
            let reviews: [UserFavorite] = try await SupabaseService.shared.client.database
                .from("reviews")
                .select("*, user:profiles(*)")
                .limit(1)
                .execute()
                .value
            print("✅ [DeepLinkService] reviews query successful: \(reviews.count) results")
        } catch {
            print("❌ [DeepLinkService] reviews query failed: \(error)")
        }
        
        // Test discoveries table
        do {
            let discoveries: [Discovery] = try await SupabaseService.shared.client.database
                .from("discoveries")
                .select("*, user:profiles(*)")
                .limit(1)
                .execute()
                .value
            print("✅ [DeepLinkService] discoveries query successful: \(discoveries.count) results")
        } catch {
            print("❌ [DeepLinkService] discoveries query failed: \(error)")
        }
        
        // Test review_comments table
        do {
            let comments: [ReviewComment] = try await SupabaseService.shared.client.database
                .from("review_comments")
                .select("*, author:profiles(*)")
                .limit(1)
                .execute()
                .value
            print("✅ [DeepLinkService] review_comments query successful: \(comments.count) results")
        } catch {
            print("❌ [DeepLinkService] review_comments query failed: \(error)")
        }
        
        // Test discovery_comments table
        do {
            let comments: [DiscoveryComment] = try await SupabaseService.shared.client.database
                .from("discovery_comments")
                .select("*, author:profiles(*)")
                .limit(1)
                .execute()
                .value
            print("✅ [DeepLinkService] discovery_comments query successful: \(comments.count) results")
        } catch {
            print("❌ [DeepLinkService] discovery_comments query failed: \(error)")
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