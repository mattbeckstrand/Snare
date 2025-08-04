import SwiftUI
import Supabase

struct NotificationView: View {
    @EnvironmentObject var deepLinkService: DeepLinkService
    @StateObject private var notificationService = NotificationService.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.presentationMode) private var presentationMode
    @State private var isProcessingAction = false // Prevent race conditions
    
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
            print("🔗 NotificationView: View appeared")
            
            // Reset processing state to handle edge cases
            isProcessingAction = false
            
            // Clear NavigationCoordinator state to ensure fresh navigation for subsequent taps
            NavigationCoordinator.shared.clearAll()
            
            Task {
                // Only fetch notifications if we don't have any loaded
                if notificationService.individualNotifications.isEmpty {
                    print("🔗 NotificationView: No notifications loaded, fetching...")
                    await notificationService.fetchIndividualNotifications()
                } else {
                    print("🔗 NotificationView: Notifications already loaded (\(notificationService.individualNotifications.count) items)")
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .followRequestsChanged)) { _ in
            Task {
                // Clear relationship cache when follow requests change
                notificationService.clearAllRelationshipCache()
                await notificationService.fetchIndividualNotifications()
            }
        }
        .onDisappear {
            // Reset processing state to prevent stuck state
            isProcessingAction = false
            
            // Ensure notifications are marked as read when leaving the view
            Task {
                await notificationService.markAllAsRead()
            }
            
            // Clear relationship cache to ensure fresh data on next load
            notificationService.clearAllRelationshipCache()
        }
    }
    
    private var headerView: some View {
        VStack(spacing: 0) {
            HStack {
                FrostedIconButton(
                    systemName: "chevron.left",
                    size: 34
                ) {
                    dismiss()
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
            if notificationService.individualNotifications.isEmpty {
                // This shouldn't happen since we check for empty state above, but just in case
                Text("No notifications to display")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .listRowBackground(Color.clear)
            } else {
                ForEach(notificationService.individualNotifications) { notification in
                    NotificationRow(notification: notification) {
                        handleNotificationTap(notification)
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
        }
        .listStyle(PlainListStyle())
        .background(Color(.systemBackground))
        .scrollContentBackground(.hidden)
    }
    
    private func deleteNotification(_ notification: IndividualNotification) async {
        print("🔗 NotificationView: Deleting notification: \(notification.id)")
        
        do {
            // Remove from local array first for immediate UI feedback
            await MainActor.run {
                if let index = notificationService.individualNotifications.firstIndex(where: { $0.id == notification.id }) {
                    notificationService.individualNotifications.remove(at: index)
                    print("🔗 NotificationView: Removed notification from local array")
                } else {
                    print("🔗 NotificationView: Warning - notification not found in local array")
                }
            }
            
            // Delete from database
            try await notificationService.deleteIndividualNotification(notification.id)
            print("🔗 NotificationView: Successfully deleted notification from database")
            
            // Refresh unread count
            await notificationService.fetchUnreadCount()
            
        } catch {
            print("🔗 NotificationView: Error deleting notification: \(error)")
            
            // If deletion failed, refresh the notifications to restore the deleted one
            await notificationService.fetchIndividualNotifications()
            
            // Set error message for user feedback
            await MainActor.run {
                notificationService.error = "Failed to delete notification. Please try again."
            }
        }
    }
    
    /// Refresh notifications with retry logic and improved error handling
    private func refreshNotificationsWithRetry() async {
        print("🔗 NotificationView: Starting notification refresh with retry")
        var attempts = 0
        let maxAttempts = 3
        
        while attempts < maxAttempts {
            attempts += 1
            print("🔗 NotificationView: Refresh attempt \(attempts)/\(maxAttempts)")
            
            // Clear any existing error state before this attempt
            await MainActor.run {
                notificationService.error = nil
            }
            
            do {
                await notificationService.fetchIndividualNotifications()
                
                // Check if the refresh succeeded (no error was set)
                if notificationService.error == nil {
                    print("🔗 NotificationView: Refresh successful on attempt \(attempts)")
                    return
                } else {
                    print("🔗 NotificationView: Refresh failed with error: \(notificationService.error ?? "unknown")")
                }
            } catch {
                print("🔗 NotificationView: Refresh attempt \(attempts) failed with exception: \(error)")
                // If there was an exception, set the error
                await MainActor.run {
                    notificationService.error = "Failed to load notifications: \(error.localizedDescription)"
                }
            }
            
            if attempts < maxAttempts {
                // Wait before retry with exponential backoff: 0.5s, 1s, 2s
                let delay = UInt64(500_000_000 * Int(pow(2.0, Double(attempts - 1))))
                print("🔗 NotificationView: Waiting \(delay / 1_000_000_000) seconds before retry")
                try? await Task.sleep(nanoseconds: delay)
            }
        }
        
        // All retries failed - set a generic error if none exists
        await MainActor.run {
            if notificationService.error == nil {
                notificationService.error = "Failed to load notifications after multiple attempts. Please check your connection and try again."
            }
        }
        print("🔗 NotificationView: All refresh attempts failed")
    }
    
    private func handleNotificationTap(_ notification: IndividualNotification) {
        // Prevent multiple simultaneous navigation attempts
        guard !isProcessingAction else {
            print("🔗 NotificationView: Already processing navigation, ignoring tap")
            return
        }
        
        print("🔗 NotificationView: handleNotificationTap called for notification type: \(notification.type)")
        print("🔗 NotificationView: contentId: \(notification.contentId?.uuidString ?? "nil")")
        print("🔗 NotificationView: contentType: \(notification.contentType ?? "nil")")
        print("🔗 NotificationView: actorId: \(notification.actorId)")
        print("🔗 NotificationView: Starting navigation process...")
        
        // Don't trigger navigation for follow request notifications
        if notification.type == .followRequest {
            print("🔗 NotificationView: Follow request - no navigation needed")
            return
        }
        
        // Set processing state
        isProcessingAction = true
        print("🔗 NotificationView: Set processing state to true")
        
        // Set up a timeout to reset processing state (safety mechanism)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
            if self.isProcessingAction {
                print("🔗 NotificationView: Processing state timeout, resetting")
                self.isProcessingAction = false
            }
        }
        
        // Set up navigation using NavigationCoordinator
        Task {
            let coordinator = NavigationCoordinator.shared
            var request: NavigationRequest?
            
            print("🔗 NotificationView: Creating navigation request...")
            
            // Create navigation request based on notification type
            switch notification.type {
            case .follow:
                print("🔗 NotificationView: Creating follow navigation request")
                request = NavigationRequest(
                    destination: .profile(notification.actorId),
                    requiredTab: 0, // Home tab
                    requiresSheetDismissal: true,
                    asyncValidation: {
                        await DeepLinkService.shared.validateProfileExists(notification.actorId)
                    }
                )
                
            case .like, .repost:
                guard let contentId = notification.contentId,
                      let type = notification.contentType else {
                    print("🔗 NotificationView: Missing contentId or contentType for like/repost notification")
                    await MainActor.run { isProcessingAction = false }
                    return
                }
                
                print("🔗 NotificationView: Creating like/repost navigation request for type: \(type)")
                
                switch type {
                case "review":
                    request = NavigationRequest(
                        destination: .review(contentId.uuidString),
                        requiredTab: nil,
                        requiresSheetDismissal: true,
                        asyncValidation: nil
                    )
                case "discovery":
                    request = NavigationRequest(
                        destination: .discovery(contentId.uuidString),
                        requiredTab: nil,
                        requiresSheetDismissal: true,
                        asyncValidation: nil
                    )
                case "comment":
                    // For comment likes/reposts, navigate to the comment detail view
                    request = NavigationRequest(
                        destination: .comment(contentId.uuidString),
                        requiredTab: nil,
                        requiresSheetDismissal: true,
                        asyncValidation: nil
                    )
                default:
                    print("🔗 NotificationView: Unknown content type for like/repost: \(type)")
                    await MainActor.run { isProcessingAction = false }
                    return
                }
                
            case .comment, .mention:
                guard let contentId = notification.contentId,
                      let type = notification.contentType else {
                    print("🔗 NotificationView: Missing contentId or contentType for comment/mention notification")
                    await MainActor.run { isProcessingAction = false }
                    return
                }
                
                print("🔗 NotificationView: Creating comment/mention navigation request for type: \(type)")
                
                switch type {
                case "review":
                    request = NavigationRequest(
                        destination: .review(contentId.uuidString),
                        requiredTab: nil,
                        requiresSheetDismissal: true,
                        asyncValidation: nil
                    )
                case "discovery":
                    request = NavigationRequest(
                        destination: .discovery(contentId.uuidString),
                        requiredTab: nil,
                        requiresSheetDismissal: true,
                        asyncValidation: nil
                    )
                default:
                    print("🔗 NotificationView: Unknown content type for comment/mention: \(type)")
                    await MainActor.run { isProcessingAction = false }
                    return
                }
                
            case .commentReply:
                // For comment replies, we need to navigate to the comment detail view
                // The contentId should be the comment ID that was replied to
                guard let commentId = notification.contentId else {
                    print("🔗 NotificationView: Missing contentId for comment reply notification")
                    await MainActor.run { isProcessingAction = false }
                    return
                }
                
                print("🔗 NotificationView: Creating comment reply navigation request")
                request = NavigationRequest(
                    destination: .comment(commentId.uuidString),
                    requiredTab: nil,
                    requiresSheetDismissal: true,
                    asyncValidation: nil
                )
                
            default:
                print("🔗 NotificationView: Unhandled notification type: \(notification.type)")
                await MainActor.run { isProcessingAction = false }
                return
            }
            
            // Enqueue the navigation request if we have one
            if let navigationRequest = request {
                print("🔗 NotificationView: Enqueuing navigation request for type: \(notification.type)")
                coordinator.enqueue(navigationRequest)
                
                // Dismiss the notification view
                await MainActor.run {
                    print("🔗 NotificationView: Dismissing notification view")
                    dismiss()
                }
                
                // Reset processing state after a short delay to allow navigation to complete
                // This ensures the notification can be tapped again when returning to the view
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    self.isProcessingAction = false
                    print("🔗 NotificationView: Reset processing state, notification can be tapped again")
                }
            } else {
                print("🔗 NotificationView: Failed to create navigation request for notification type: \(notification.type)")
                await MainActor.run { isProcessingAction = false }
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
    
    var body: some View {
        HStack(spacing: 12) {
            // Content area (avatar + text) wrapped in a button
            Button(action: {
                handleContentTap()
            }) {
                HStack(spacing: 12) {
                    // Avatar with unread indicator
                    ZStack(alignment: .topTrailing) {
                        ProfileAvatar(
                            avatarUrl: notification.actorAvatarUrl,
                            size: 40
                        )
                        
                        // Red dot for unread notifications
                        if !notification.isRead {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 12, height: 12)
                                .offset(x: 2, y: -2)
                        }
                    }
                    
                    // Content
                    VStack(alignment: .leading, spacing: 4) {
                        Text(notification.message)
                            .font(.system(size: 15))
                            .foregroundColor(notification.isRead ? .primary : .primary)
                            .multilineTextAlignment(.leading)
                            .fontWeight(notification.isRead ? .regular : .semibold)
                        
                        Text(formatTimestamp(notification.createdAt))
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                }
            }
            .buttonStyle(PlainButtonStyle())
            
            // Button area (separate from content)
            if notification.type == .follow {
                followButton
            } else if notification.type == .followRequest {
                followRequestButtons
            } else {
                // Icon for other notification types
                Image(systemName: notification.type.icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(notification.type.color)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(notification.isRead ? Color(.systemBackground) : Color(.systemGray6).opacity(0.3))
        .contentShape(Rectangle())
        .onAppear {
            if notification.type == .follow || notification.type == .followRequest {
                loadRelationshipStatus()
            }
        }
    }
    
    private func handleContentTap() {
        // Don't trigger navigation for follow request notifications
        if notification.type != .followRequest {
            print("🔗 NotificationRow: Content area tapped for notification type: \(notification.type)")
            onTap()
        } else {
            print("🔗 NotificationRow: Follow request - not calling onTap for content area")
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
            .buttonStyle(PlainButtonStyle())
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
            .buttonStyle(PlainButtonStyle())
            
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
            .buttonStyle(PlainButtonStyle())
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
        // Check cache first
        if let cachedStatus = notificationService.getCachedRelationshipStatus(for: notification.actorId) {
            self.relationshipStatus = cachedStatus
            return
        }
        
        // Load from server if not cached
        Task {
            do {
                let status = try await relationshipService.getRelationshipStatus(for: notification.actorId)
                await MainActor.run {
                    self.relationshipStatus = status
                    // Cache the result
                    notificationService.cacheRelationshipStatus(status, for: notification.actorId)
                }
            } catch {
                print("🔗 NotificationRow: Error loading relationship status: \(error)")
                // Keep the default status (.notFollowing) on error
            }
        }
    }
    
    private func handleFollowAction() {
        guard !isLoadingRelationship else { return }
        
        // Optimistic UI update for immediate feedback
        let currentStatus = relationshipStatus
        let newStatus: RelationshipStatus
        
        switch currentStatus {
        case .notFollowing:
            newStatus = .following
        case .following, .pending:
            newStatus = .notFollowing
        case .isSelf, .hasPendingRequest:
            return // No action for self or pending requests
        }
        
        // Update UI immediately
        relationshipStatus = newStatus
        notificationService.cacheRelationshipStatus(newStatus, for: notification.actorId)
        isLoadingRelationship = true
        
        Task {
            do {
                // Add timeout to prevent hanging operations
                let task = Task {
                    switch currentStatus {
                    case .notFollowing:
                        try await relationshipService.follow(userId: notification.actorId, isPrivate: false)
                    case .following, .pending:
                        try await relationshipService.unfollow(userId: notification.actorId)
                    case .isSelf, .hasPendingRequest:
                        break // No action for self or pending requests
                    }
                }
                
                // Wait for task with timeout
                try await withTimeout(seconds: 10) {
                    try await task.value
                }
                
                // Success - status is already updated optimistically
                print("🔗 NotificationRow: Follow action completed successfully")
            } catch {
                print("🔗 NotificationRow: Error handling follow action: \(error)")
                // Revert optimistic update on error
                await MainActor.run {
                    self.relationshipStatus = currentStatus
                    notificationService.cacheRelationshipStatus(currentStatus, for: notification.actorId)
                }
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
                // Add timeout to prevent hanging operations
                let task = Task {
                    try await relationshipService.acceptFollowRequest(from: notification.actorId)
                }
                
                try await withTimeout(seconds: 10) {
                    try await task.value
                }
                
                await MainActor.run {
                    self.relationshipStatus = .following
                    notificationService.cacheRelationshipStatus(.following, for: notification.actorId)
                }
                
                // Create updated notification with follow type
                let updatedNotification = IndividualNotification(
                    id: notification.id,
                    type: .follow,
                    message: "\(notification.actorDisplayName) followed you",
                    actorId: notification.actorId,
                    actorDisplayName: notification.actorDisplayName,
                    actorAvatarUrl: notification.actorAvatarUrl,
                    contentId: notification.contentId,
                    contentTitle: notification.contentTitle,
                    contentType: notification.contentType,
                    isRead: notification.isRead,
                    createdAt: notification.createdAt,
                    unifiedData: notification.unifiedData
                )
                
                // Update the notification in the service
                notificationService.updateLocalNotification(updatedNotification)
                
                // Update the notification in the database to change from follow_request to follow
                try await notificationService.updateNotificationType(from: "follow_request", to: "follow", notificationId: notification.id, newMessage: "\(notification.actorDisplayName) followed you")
                
                // Post notification to refresh other views that might show follow requests
                NotificationCenter.default.post(name: .followRequestsChanged, object: nil)
            } catch {
                print("🔗 NotificationRow: Error accepting follow request: \(error)")
                // Could show a toast or alert here for user feedback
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
                // Add timeout to prevent hanging operations
                let task = Task {
                    try await relationshipService.declineFollowRequest(from: notification.actorId)
                }
                
                try await withTimeout(seconds: 10) {
                    try await task.value
                }
                
                await MainActor.run {
                    self.relationshipStatus = .notFollowing
                    notificationService.cacheRelationshipStatus(.notFollowing, for: notification.actorId)
                }
                
                // Remove the notification from the service
                notificationService.removeLocalNotification(notification.id)
                
                // Delete the notification from the database
                try await notificationService.deleteIndividualNotification(notification.id)
                
                // Post notification to refresh other views that might show follow requests
                NotificationCenter.default.post(name: .followRequestsChanged, object: nil)
            } catch {
                print("🔗 NotificationRow: Error declining follow request: \(error)")
                // Could show a toast or alert here for user feedback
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
    
    // Helper function for timeout
    private func withTimeout<T>(seconds: TimeInterval, operation: @escaping () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                throw TimeoutError()
            }
            
            let result = try await group.next()!
            group.cancelAll()
            return result
        }
    }
    
    private struct TimeoutError: Error {}
}

#Preview {
    NotificationView()
        .environmentObject(DeepLinkService.shared)
} 
