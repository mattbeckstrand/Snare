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
                // Only fetch notifications if we don't have any loaded
                if notificationService.individualNotifications.isEmpty {
                    await notificationService.fetchIndividualNotifications()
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
            Task {
                await notificationService.markAllAsRead()
            }
        }
    }
    
    private var headerView: some View {
        VStack(spacing: 0) {
            HStack {
                FrostedIconButton(
                    systemName: "chevron.left",
                    size: 34
                ) {
                    presentationMode.wrappedValue.dismiss()
                }
                
                Text("Notifications")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity)
                
                // Invisible spacer to balance the back button
                Rectangle()
                    .fill(Color.clear)
                    .frame(width: 34, height: 34)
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
        
        do {
            // Remove from local array first for immediate UI feedback
            await MainActor.run {
                if let index = notificationService.individualNotifications.firstIndex(where: { $0.id == notification.id }) {
                    notificationService.individualNotifications.remove(at: index)
                }
            }
            
            // Delete from database
            try await notificationService.deleteIndividualNotification(notification.id)
            
            // Refresh unread count
            await notificationService.fetchUnreadCount()
            
        } catch {
            
            // If deletion failed, refresh the notifications to restore the deleted one
            await notificationService.fetchIndividualNotifications()
        }
    }
    
    /// Refresh notifications with retry logic and improved error handling
    private func refreshNotificationsWithRetry() async {
        
        var attempts = 0
        let maxAttempts = 3
        
        while attempts < maxAttempts {
            attempts += 1
            
            // Clear any existing error state before this attempt
            notificationService.error = nil
            
            await notificationService.fetchIndividualNotifications()
            
            // Check if the refresh succeeded (no error was set)
            if notificationService.error == nil {
                return
            } else {
                
                if attempts < maxAttempts {
                    // Wait before retry with exponential backoff: 0.5s, 1s
                    let delay = UInt64(500_000_000 * Int(pow(2.0, Double(attempts - 1))))
                    try? await Task.sleep(nanoseconds: delay)
                } else {
                    // All retries failed - the error is already set by NotificationService
                }
            }
        }
    }
    
    private func handleNotificationTap(_ notification: IndividualNotification) {
        
        // Mark notification as read and update unread count
        Task {
            await notificationService.markIndividualAsRead(notification.id)
            // Ensure unread count is updated
            await notificationService.fetchUnreadCount()
        }
        
        // For follow notifications, set up navigation before dismissing
        if notification.type == .follow {
            deepLinkService.activeProfileID = notification.actorId
            deepLinkService.shouldNavigate = true
            
            // Dismiss the notification view after setting up navigation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                presentationMode.wrappedValue.dismiss()
            }
            
            // Don't reset navigation state here - let HomeView handle it when profile view is dismissed
        } else if notification.type == .followRequest {
            // For follow request notifications, don't navigate - just handle the request
            // Don't dismiss the view - let the user interact with accept/decline buttons
            // The notification will be removed from the list after accept/decline action
        } else {
            // For other notifications, dismiss first then navigate
            presentationMode.wrappedValue.dismiss()
            
                        // Add a small delay to ensure the view is dismissed before navigation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                // Navigate based on notification type using DeepLinkService
            switch notification.type {
            case .like, .repost:
                // For likes and reposts, navigate to the parent content (review or discovery)
                if let contentId = notification.contentId {
                    if notification.contentType == "review" {
                        deepLinkService.activeReview = (contentId.uuidString, nil)
                        deepLinkService.shouldNavigate = true
                    } else if notification.contentType == "discovery" {
                        deepLinkService.activeDiscovery = (contentId.uuidString, nil)
                        deepLinkService.shouldNavigate = true
                    }
                }
                
            case .comment:
                // For comments, navigate to the parent content and highlight the specific comment
                if let contentId = notification.contentId {
                    if notification.contentType == "review" {
                        deepLinkService.activeReview = (contentId.uuidString, nil)
                        // Set target comment ID if available
                        if let commentId = notification.unifiedData?["commentId"] {
                            deepLinkService.targetCommentId = UUID(uuidString: commentId)
                        }
                        deepLinkService.shouldNavigate = true
                    } else if notification.contentType == "discovery" {
                        deepLinkService.activeDiscovery = (contentId.uuidString, nil)
                        // Set target comment ID if available
                        if let commentId = notification.unifiedData?["commentId"] {
                            deepLinkService.targetCommentId = UUID(uuidString: commentId)
                        }
                        deepLinkService.shouldNavigate = true
                    }
                }
                
            case .follow:
                // Follow notifications are handled separately above, so this case should not be reached
                break
                
            case .followRequest:
                // Follow request notifications are handled separately above, so this case should not be reached
                break
                
            case .mention:
                // For mentions, navigate to the comment detail
                if let contentId = notification.contentId {
                    // Navigate to the parent content and highlight the mentioned comment
                    if notification.contentType == "review" {
                        deepLinkService.activeReview = (contentId.uuidString, nil)
                        if let commentId = notification.unifiedData?["commentId"] {
                            deepLinkService.targetCommentId = UUID(uuidString: commentId)
                        }
                        deepLinkService.shouldNavigate = true
                    } else if notification.contentType == "discovery" {
                        deepLinkService.activeDiscovery = (contentId.uuidString, nil)
                        if let commentId = notification.unifiedData?["commentId"] {
                            deepLinkService.targetCommentId = UUID(uuidString: commentId)
                        }
                        deepLinkService.shouldNavigate = true
                    }
                }
                
            case .message:
                // Navigate to messages (you may need to implement this based on your app structure)
                // TODO: Implement messages navigation
                break
                
            case .listeningActivity:
                // Navigate to home or activity feed
                // TODO: Implement activity feed navigation
                break
            }
            
            // Reset navigation state after a longer delay to allow the navigation to be processed
            // Don't reset immediately for profile navigation to ensure it works properly
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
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
            }
            
            await MainActor.run {
                self.isLoadingRelationship = false
            }
        }
    }
    
    private func handleAcceptFollowRequest() {
        guard !isLoadingRelationship else { 
            return 
        }
        
        isLoadingRelationship = true
        
        Task {
            do {
                try await relationshipService.acceptFollowRequest(from: currentNotification.actorId)
                
                await MainActor.run {
                    self.relationshipStatus = .following
                }
                
                // Update the notification to show as a follow notification instead of follow request
                if let index = notificationService.individualNotifications.firstIndex(where: { $0.id == currentNotification.id }) {
                    // Create a new notification with follow type
                    let updatedNotification = IndividualNotification(
                        id: currentNotification.id,
                        type: .follow,
                        message: "\(currentNotification.actorDisplayName) followed you",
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
                }
                
                // Update the notification in the database to change from follow_request to follow
                try await notificationService.updateNotificationType(from: "follow_request", to: "follow", notificationId: currentNotification.id, newMessage: "\(currentNotification.actorDisplayName) followed you")
                
                // Post notification to refresh other views that might show follow requests
                NotificationCenter.default.post(name: .followRequestsChanged, object: nil)
            } catch {
            }
            
            await MainActor.run {
                self.isLoadingRelationship = false
            }
        }
    }
    
    private func handleDeclineFollowRequest() {
        guard !isLoadingRelationship else { 
            return 
        }
        
        isLoadingRelationship = true
        
        Task {
            do {
                try await relationshipService.declineFollowRequest(from: currentNotification.actorId)
                
                await MainActor.run {
                    self.relationshipStatus = .notFollowing
                }
                
                // Remove the current follow request notification from the list
                if let index = notificationService.individualNotifications.firstIndex(where: { $0.id == currentNotification.id }) {
                    notificationService.individualNotifications.remove(at: index)
                }
                
                // Delete the notification from the database
                try await notificationService.deleteIndividualNotification(currentNotification.id)
                
                // Post notification to refresh other views that might show follow requests
                NotificationCenter.default.post(name: .followRequestsChanged, object: nil)
            } catch {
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
