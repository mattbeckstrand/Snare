import SwiftUI
import Supabase

struct NotificationView: View {
    @EnvironmentObject var deepLinkService: DeepLinkService
    @StateObject private var notificationService = NotificationService.shared
    @Environment(\.presentationMode) private var presentationMode
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            headerView
            
            // Content
            if notificationService.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 40)
            } else if let error = notificationService.error {
                VStack(spacing: 16) {
                    Text(error)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, alignment: .center)
                    
                    Button("Try Again") {
                        Task {
                            notificationService.error = nil
                            await notificationService.fetchIndividualNotifications()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.top, 40)
            } else if notificationService.individualNotifications.isEmpty {
                emptyStateView
            } else {
                notificationList
                    .refreshable {
                        await refreshNotificationsWithRetry()
                    }
            }
        }
        .navigationBarHidden(true)
        .onAppear {
            Task {
                print("👁️👁️👁️ [NotificationView] View appeared, notifications count: \(notificationService.individualNotifications.count)")
                // Only fetch notifications if we don't have any loaded
                if notificationService.individualNotifications.isEmpty {
                    print("📥📥📥 [NotificationView] No notifications loaded, fetching...")
                    await notificationService.fetchIndividualNotifications()
                    print("📦📦📦 [NotificationView] After fetch, notifications count: \(notificationService.individualNotifications.count)")
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .followRequestsChanged)) { _ in
            Task {
                await notificationService.fetchIndividualNotifications()
            }
        }
        .onDisappear {
            // Ensure notifications are marked as read when leaving the view
            print("👋👋👋 [NotificationView] View disappearing - marking all notifications as read")
            Task {
                await notificationService.markAllAsRead()
                // Debug the state after marking as read
                await MainActor.run {
                    notificationService.debugNotificationState()
                }
            }
        }
    }
    
    private var headerView: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: {
                    presentationMode.wrappedValue.dismiss()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .medium))
                        Text("Back")
                            .font(.system(size: 16, weight: .medium))
                    }
                    .foregroundColor(.blue)
                }
                
                Text("Notifications")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity)
                
                // Invisible spacer to balance the back button
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .medium))
                    Text("Back")
                        .font(.system(size: 16, weight: .medium))
                }
                .foregroundColor(.clear)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            
            // Bottom border line
            Rectangle()
                .fill(Color(.systemGray5))
                .frame(height: 0.5)
        }
        .background(Color(.systemBackground))
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 24) {
            Image(systemName: "bell.slash")
                .font(.system(size: 48, weight: .light))
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text("No notifications yet")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("When you get notifications, they'll appear here")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
    
        private var notificationList: some View {
        List {
            ForEach(notificationService.individualNotifications) { notification in
                
                NotificationRow(notification: notification) {
                    handleNotificationTap(notification)
                }
                .onTapGesture {
                    // Don't trigger navigation for follow request notifications
                    if notification.type != .followRequest {
                        handleNotificationTap(notification)
                    }
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        print("🗑️ [NotificationView] Delete button tapped for notification: \(notification.id)")
                        Task {
                            await deleteNotification(notification)
                        }
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .overlay(
                    // Add separator line at the bottom (except for last item)
                    Group {
                        if notification.id != notificationService.individualNotifications.last?.id {
                            VStack {
                                Spacer()
                                Rectangle()
                                    .fill(Color(.systemGray6))
                                    .frame(height: 0.5)
                                    .padding(.leading, 72) // Align with content
                            }
                        }
                    }
                )
            }
        }
        .listStyle(PlainListStyle())
        .background(Color(.systemBackground))
    }
    
    private func deleteNotification(_ notification: IndividualNotification) async {
        print("🗑️ [NotificationView] Deleting notification: \(notification.id)")
        print("🗑️ [NotificationView] Current notifications count: \(notificationService.individualNotifications.count)")
        
        do {
            // Remove from local array first for immediate UI feedback
            await MainActor.run {
                if let index = notificationService.individualNotifications.firstIndex(where: { $0.id == notification.id }) {
                    notificationService.individualNotifications.remove(at: index)
                    print("🗑️ [NotificationView] Removed notification from local array at index: \(index)")
                } else {
                    print("❌ [NotificationView] Could not find notification in local array")
                }
            }
            
            // Delete from database
            try await notificationService.deleteIndividualNotification(notification.id)
            
            // Refresh unread count
            await notificationService.fetchUnreadCount()
            
            print("✅ [NotificationView] Successfully deleted notification: \(notification.id)")
        } catch {
            print("❌ [NotificationView] Failed to delete notification: \(error)")
            
            // If deletion failed, refresh the notifications to restore the deleted one
            await notificationService.fetchIndividualNotifications()
        }
    }
    
    /// Refresh notifications with retry logic and improved error handling
    private func refreshNotificationsWithRetry() async {
        print("🔄 [NotificationView] Starting refresh with retry logic...")
        
        var attempts = 0
        let maxAttempts = 3
        
        while attempts < maxAttempts {
            attempts += 1
            print("🔄 [NotificationView] Refresh attempt \(attempts)/\(maxAttempts)")
            
            // Clear any existing error state before this attempt
            notificationService.error = nil
            
            await notificationService.fetchIndividualNotifications()
            
            // Check if the refresh succeeded (no error was set)
            if notificationService.error == nil {
                print("✅ [NotificationView] Refresh succeeded on attempt \(attempts)")
                return
            } else {
                print("❌ [NotificationView] Refresh attempt \(attempts) failed: \(notificationService.error ?? "Unknown error")")
                
                if attempts < maxAttempts {
                    // Wait before retry with exponential backoff: 0.5s, 1s
                    let delay = UInt64(500_000_000 * Int(pow(2.0, Double(attempts - 1))))
                    print("⏱️ [NotificationView] Waiting \(Double(delay) / 1_000_000_000)s before retry...")
                    try? await Task.sleep(nanoseconds: delay)
                } else {
                    // All retries failed - the error is already set by NotificationService
                    print("💥 [NotificationView] All refresh attempts failed")
                }
            }
        }
    }
    
    private func handleNotificationTap(_ notification: IndividualNotification) {
        print("👆👆👆 [NotificationView] Handling tap for notification: \(notification.id)")
        print("📋📋📋 [NotificationView] Type: \(notification.type), ContentType: \(notification.contentType ?? "nil")")
        print("🆔🆔🆔 [NotificationView] ContentId: \(notification.contentId?.uuidString ?? "nil")")
        print("👤👤👤 [NotificationView] ActorId: \(notification.actorId.uuidString)")
        print("📊📊📊 [NotificationView] UnifiedData: \(notification.unifiedData ?? [:])")
        print("💬💬💬 [NotificationView] Message: \(notification.message)")
        
        // Mark notification as read and update unread count
        print("✅✅✅ [NotificationView] Marking notification as read: \(notification.id)")
        Task {
            await notificationService.markIndividualAsRead(notification.id)
            // Ensure unread count is updated
            await notificationService.fetchUnreadCount()
        }
        
        // For follow notifications, set up navigation before dismissing
        if notification.type == .follow {
            print("🔔 [NotificationView] Setting up profile navigation for: \(notification.actorId)")
            deepLinkService.activeProfileID = notification.actorId
            deepLinkService.shouldNavigate = true
            
            // Dismiss the notification view after setting up navigation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                presentationMode.wrappedValue.dismiss()
            }
            
            // Don't reset navigation state here - let HomeView handle it when profile view is dismissed
            print("🔔 [NotificationView] Profile navigation set up, letting HomeView handle cleanup")
        } else if notification.type == .followRequest {
            // For follow request notifications, don't navigate - just handle the request
            print("🔔 [NotificationView] Follow request notification - no navigation needed")
            // Don't dismiss the view - let the user interact with accept/decline buttons
            // The notification will be removed from the list after accept/decline action
        } else {
            // For other notifications, dismiss first then navigate
            presentationMode.wrappedValue.dismiss()
            
                        // Add a small delay to ensure the view is dismissed before navigation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                print("🔔 [NotificationView] Starting navigation after delay")
                // Navigate based on notification type using DeepLinkService
            switch notification.type {
            case .like, .repost:
                // For likes and reposts, navigate to the parent content (review or discovery)
                if let contentId = notification.contentId {
                    if notification.contentType == "review" {
                        print("🔔 [NotificationView] Navigating to review: \(contentId)")
                        deepLinkService.activeReview = (contentId.uuidString, nil)
                        deepLinkService.shouldNavigate = true
                        print("🔔 [NotificationView] Set activeReview: \(contentId.uuidString), shouldNavigate: \(deepLinkService.shouldNavigate)")
                    } else if notification.contentType == "discovery" {
                        print("🔔 [NotificationView] Navigating to discovery: \(contentId)")
                        deepLinkService.activeDiscovery = (contentId.uuidString, nil)
                        deepLinkService.shouldNavigate = true
                        print("🔔 [NotificationView] Set activeDiscovery: \(contentId.uuidString), shouldNavigate: \(deepLinkService.shouldNavigate)")
                    }
                }
                
            case .comment:
                // For comments, navigate to the parent content and highlight the specific comment
                if let contentId = notification.contentId {
                    if notification.contentType == "review" {
                        print("🔔 [NotificationView] Navigating to review comment: \(contentId)")
                        deepLinkService.activeReview = (contentId.uuidString, nil)
                        // Set target comment ID if available
                        if let commentId = notification.unifiedData?["commentId"] {
                            deepLinkService.targetCommentId = UUID(uuidString: commentId)
                            print("🔔 [NotificationView] Set targetCommentId for review comment: \(commentId)")
                        } else {
                            print("🔔 [NotificationView] No commentId found in unifiedData for review comment: \(notification.unifiedData ?? [:])")
                        }
                        deepLinkService.shouldNavigate = true
                    } else if notification.contentType == "discovery" {
                        print("🔔 [NotificationView] Navigating to discovery comment: \(contentId)")
                        deepLinkService.activeDiscovery = (contentId.uuidString, nil)
                        // Set target comment ID if available
                        if let commentId = notification.unifiedData?["commentId"] {
                            deepLinkService.targetCommentId = UUID(uuidString: commentId)
                            print("🔔 [NotificationView] Set targetCommentId for discovery comment: \(commentId)")
                        } else {
                            print("🔔 [NotificationView] No commentId found in unifiedData for discovery comment: \(notification.unifiedData ?? [:])")
                        }
                        deepLinkService.shouldNavigate = true
                    }
                }
                
            case .follow:
                // Follow notifications are handled separately above, so this case should not be reached
                print("🔔 [NotificationView] Follow notification - should be handled separately")
                break
                
            case .followRequest:
                // Follow request notifications are handled separately above, so this case should not be reached
                print("🔔 [NotificationView] Follow request notification - should be handled separately")
                break
                
            case .mention:
                // For mentions, navigate to the comment detail
                if let contentId = notification.contentId {
                    print("🔔 [NotificationView] Mention notification - navigating to comment: \(contentId)")
                    // Navigate to the parent content and highlight the mentioned comment
                    if notification.contentType == "review" {
                        deepLinkService.activeReview = (contentId.uuidString, nil)
                        if let commentId = notification.unifiedData?["commentId"] {
                            deepLinkService.targetCommentId = UUID(uuidString: commentId)
                            print("🔔 [NotificationView] Set targetCommentId for mention in review: \(commentId)")
                        } else {
                            print("🔔 [NotificationView] No commentId found in unifiedData for mention in review: \(notification.unifiedData ?? [:])")
                        }
                        deepLinkService.shouldNavigate = true
                    } else if notification.contentType == "discovery" {
                        deepLinkService.activeDiscovery = (contentId.uuidString, nil)
                        if let commentId = notification.unifiedData?["commentId"] {
                            deepLinkService.targetCommentId = UUID(uuidString: commentId)
                            print("🔔 [NotificationView] Set targetCommentId for mention in discovery: \(commentId)")
                        } else {
                            print("🔔 [NotificationView] No commentId found in unifiedData for mention in discovery: \(notification.unifiedData ?? [:])")
                        }
                        deepLinkService.shouldNavigate = true
                    }
                }
                
            case .message:
                // Navigate to messages (you may need to implement this based on your app structure)
                print("🔔 [NotificationView] Message notification - would navigate to messages")
                // TODO: Implement messages navigation
                break
                
            case .listeningActivity:
                // Navigate to home or activity feed
                print("🔔 [NotificationView] Listening activity notification - would navigate to activity feed")
                // TODO: Implement activity feed navigation
                break
            }
            
            // Reset navigation state after a longer delay to allow the navigation to be processed
            // Don't reset immediately for profile navigation to ensure it works properly
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                print("🔔 [NotificationView] Resetting navigation state")
                deepLinkService.resetAllState()
            }
            }
        }
    }
}



// MARK: - Notification Row Component
struct NotificationRow: View {
    let notification: IndividualNotification
    let onTap: () -> Void
    
    private let relationshipService = RelationshipService.shared
    @StateObject private var notificationService = NotificationService.shared
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isLoadingRelationship = false
    
    // Get the current notification from the service to ensure we have the latest data
    private var currentNotification: IndividualNotification {
        return notificationService.individualNotifications.first { $0.id == notification.id } ?? notification
    }
    
    var body: some View {
        HStack(spacing: 12) {
            // Avatar with unread indicator
            ZStack(alignment: .topTrailing) {
                ProfileAvatar(
                    avatarUrl: currentNotification.actorAvatarUrl,
                    size: 40
                )
                
                // Red dot for unread notifications
                if !currentNotification.isRead {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 12, height: 12)
                        .offset(x: 2, y: -2)
                }
            }
            
            // Content
            VStack(alignment: .leading, spacing: 4) {
                Text(currentNotification.message)
                    .font(.system(size: 15))
                    .foregroundColor(currentNotification.isRead ? .primary : .primary)
                    .multilineTextAlignment(.leading)
                    .fontWeight(currentNotification.isRead ? .regular : .semibold)
                
                Text(formatTimestamp(currentNotification.createdAt))
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Follow button for follow notifications
            if currentNotification.type == .follow {
                followButton
            } else if currentNotification.type == .followRequest {
                followRequestButtons
                    .allowsHitTesting(true)
            } else {
                // Icon for other notification types
                Image(systemName: currentNotification.type.icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color(currentNotification.type.color))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(currentNotification.isRead ? Color(.systemBackground) : Color(.systemGray6).opacity(0.3))
        .contentShape(Rectangle())

        .onAppear {
            if currentNotification.type == .follow || currentNotification.type == .followRequest {
                loadRelationshipStatus()
            }
        }
    }
    
    @ViewBuilder
    private var followButton: some View {
        if isLoadingRelationship {
            ProgressView()
                .scaleEffect(0.8)
        } else {
            Button(action: handleFollowAction) {
                Text(relationshipButtonText)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(relationshipButtonForegroundColor)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(relationshipButtonBackgroundColor)
                    )
            }
            .disabled(isLoadingRelationship)
        }
    }
    
    @ViewBuilder
    private var followRequestButtons: some View {
        HStack(spacing: 8) {
            Button(action: {
                print("🔔 [NotificationRow] Accept button tapped!")
                handleAcceptFollowRequest()
            }) {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 32, height: 32)
                    .background(
                        Circle()
                            .fill(Color.green)
                    )
            }
            .disabled(isLoadingRelationship)
            .allowsHitTesting(true)
            .contentShape(Circle())
            
            Button(action: {
                print("🔔 [NotificationRow] Decline button tapped!")
                handleDeclineFollowRequest()
            }) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 32, height: 32)
                    .background(
                        Circle()
                            .fill(Color.red)
                    )
            }
            .disabled(isLoadingRelationship)
            .allowsHitTesting(true)
            .contentShape(Circle())
        }
        .onAppear {
            print("🔔 [NotificationRow] Follow request buttons appeared for notification: \(notification.id)")
        }
    }
    
    private var relationshipButtonText: String {
        switch relationshipStatus {
        case .notFollowing:
            return "Follow"
        case .following:
            return "Following"
        case .pending:
            return "Pending"
        case .isSelf:
            return ""
        case .hasPendingRequest:
            return "Pending"
        }
    }
    
    private var relationshipButtonBackgroundColor: Color {
        switch relationshipStatus {
        case .notFollowing:
            return .blue
        case .following, .pending, .hasPendingRequest:
            return Color(.systemGray6)
        case .isSelf:
            return .clear
        }
    }
    
    private var relationshipButtonForegroundColor: Color {
        switch relationshipStatus {
        case .notFollowing:
            return .white
        case .following, .pending, .hasPendingRequest:
            return .primary
        case .isSelf:
            return .clear
        }
    }
    
    private func loadRelationshipStatus() {
        Task {
            do {
                let status = try await relationshipService.getRelationshipStatus(for: currentNotification.actorId)
                await MainActor.run {
                    self.relationshipStatus = status
                }
            } catch {
                print("Error loading relationship status: \(error)")
            }
        }
    }
    
    private func handleFollowAction() {
        guard !isLoadingRelationship else { return }
        
        isLoadingRelationship = true
        
        Task {
            do {
                switch relationshipStatus {
                case .notFollowing:
                    try await relationshipService.follow(userId: currentNotification.actorId, isPrivate: false)
                    await MainActor.run {
                        self.relationshipStatus = .following
                    }
                case .following, .pending:
                    try await relationshipService.unfollow(userId: notification.actorId)
                    await MainActor.run {
                        self.relationshipStatus = .notFollowing
                    }
                case .isSelf, .hasPendingRequest:
                    break // No action for self or pending requests
                }
            } catch {
                print("Error handling follow action: \(error)")
            }
            
            await MainActor.run {
                self.isLoadingRelationship = false
            }
        }
    }
    
    private func handleAcceptFollowRequest() {
        print("🔔 [NotificationRow] Accept follow request button clicked for user: \(currentNotification.actorId)")
        guard !isLoadingRelationship else { 
            print("🔔 [NotificationRow] Already loading, ignoring click")
            return 
        }
        
        isLoadingRelationship = true
        print("🔔 [NotificationRow] Starting accept follow request process...")
        
        Task {
            do {
                print("🔔 [NotificationRow] Calling relationshipService.acceptFollowRequest...")
                try await relationshipService.acceptFollowRequest(from: currentNotification.actorId)
                print("✅ [NotificationRow] Successfully accepted follow request")
                
                await MainActor.run {
                    self.relationshipStatus = .following
                }
                
                // Update the notification to show as a follow notification instead of follow request
                print("🔔 [NotificationRow] Updating notification to follow type...")
                let newMessage = "\(currentNotification.actorDisplayName) followed you"
                await MainActor.run {
                    if let index = notificationService.individualNotifications.firstIndex(where: { $0.id == currentNotification.id }) {
                        // Create a new notification with follow type
                        let updatedNotification = IndividualNotification(
                            id: currentNotification.id,
                            type: .follow,
                            message: newMessage,
                            actorId: currentNotification.actorId,
                            actorDisplayName: currentNotification.actorDisplayName,
                            actorAvatarUrl: currentNotification.actorAvatarUrl,
                            contentId: currentNotification.contentId,
                            contentTitle: currentNotification.contentTitle,
                            contentType: currentNotification.contentType,
                            isRead: currentNotification.isRead,
                            createdAt: currentNotification.createdAt,
                            unifiedData: currentNotification.unifiedData
                        )
                        notificationService.individualNotifications[index] = updatedNotification
                        print("✅ [NotificationRow] Updated notification to follow type")
                    }
                }
                
                // Update the notification in the database to change from follow_request to follow
                print("🔔 [NotificationRow] Updating notification in database...")
                try await notificationService.updateNotificationType(from: "follow_request", to: "follow", notificationId: currentNotification.id, newMessage: newMessage)
                
                // Post notification to refresh other views that might show follow requests
                NotificationCenter.default.post(name: .followRequestsChanged, object: nil)
                print("✅ [NotificationRow] Follow request accepted and notification updated")
            } catch {
                print("❌ [NotificationRow] Error accepting follow request: \(error)")
            }
            
            await MainActor.run {
                self.isLoadingRelationship = false
            }
        }
    }
    
    private func handleDeclineFollowRequest() {
        print("🔔 [NotificationRow] Decline follow request button clicked for user: \(currentNotification.actorId)")
        guard !isLoadingRelationship else { 
            print("🔔 [NotificationRow] Already loading, ignoring click")
            return 
        }
        
        isLoadingRelationship = true
        print("🔔 [NotificationRow] Starting decline follow request process...")
        
        Task {
            do {
                print("🔔 [NotificationRow] Calling relationshipService.declineFollowRequest...")
                try await relationshipService.declineFollowRequest(from: currentNotification.actorId)
                print("✅ [NotificationRow] Successfully declined follow request")
                
                await MainActor.run {
                    self.relationshipStatus = .notFollowing
                }
                
                // Remove the current follow request notification from the list
                print("🔔 [NotificationRow] Removing follow request notification from list...")
                await MainActor.run {
                    if let index = notificationService.individualNotifications.firstIndex(where: { $0.id == currentNotification.id }) {
                        notificationService.individualNotifications.remove(at: index)
                        print("✅ [NotificationRow] Removed follow request notification from list")
                    }
                }
                
                // Delete the notification from the database
                print("🔔 [NotificationRow] Deleting notification from database...")
                try await notificationService.deleteIndividualNotification(currentNotification.id)
                
                // Post notification to refresh other views that might show follow requests
                NotificationCenter.default.post(name: .followRequestsChanged, object: nil)
                print("✅ [NotificationRow] Follow request declined and notification removed")
            } catch {
                print("❌ [NotificationRow] Error declining follow request: \(error)")
            }
            
            await MainActor.run {
                self.isLoadingRelationship = false
            }
        }
    }
    
    private func formatTimestamp(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

#Preview {
    NotificationView()
        .environmentObject(DeepLinkService.shared)
} 
