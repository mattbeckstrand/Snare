import SwiftUI

struct NotificationView: View {
    @StateObject private var notificationService = NotificationService.shared
    @EnvironmentObject var deepLinkService: DeepLinkService
    @Environment(\.presentationMode) private var presentationMode
    @State private var showOnlyFollowRequests = false
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        NavigationView {
            ZStack {
                if notificationService.isLoading && notificationService.notifications.isEmpty {
                    loadingView
                } else if notificationService.notifications.isEmpty {
                    emptyView
                } else {
                    VStack(spacing: 0) {
                        // Header row with title and menu
                        HStack {
                            Text("Notifications")
                                .font(.system(size: 34, weight: .bold))
                                .foregroundColor(.primary)
                            Spacer()
                            Menu {
                                Button("Mark All as Read") {
                                    Task {
                                        await notificationService.markAllAsRead()
                                    }
                                }
                                .disabled(notificationService.unreadCount == 0)
                                Button("Clear All", role: .destructive) {
                                    Task {
                                        await notificationService.clearAllNotifications()
                                    }
                                }
                                .disabled(notificationService.notifications.isEmpty)
                                
                                #if DEBUG
                                Button("Create Test Notifications") {
                                    Task {
                                        await createTestNotifications()
                                    }
                                }
                                #endif
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.system(size: 24, weight: .bold))
                                    .foregroundColor(.primary)
                                    .padding(.trailing, 2)
                            }
                        }
                        .padding(.horizontal)
                        .padding(.top, 16) // Increased top padding
                        .padding(.bottom, 2)
                        // Toggle
                        HStack {
                            Toggle(isOn: $showOnlyFollowRequests) {
                                Text("Show only follow requests")
                                    .font(.subheadline)
                            }
                            .toggleStyle(SwitchToggleStyle())
                            .padding(.horizontal)
                            .padding(.top, 2)
                        }
                        .padding(.bottom, 20) // More space below toggle
                        notificationsList
                    }
                }
            }
            .onAppear {
                print("🔔 [NotificationView] View appeared")
                // Clear the app badge when notifications are opened
                PushNotificationService.shared.clearBadge()
                Task {
                    print("🔔 [NotificationView] Fetching notifications...")
                    await notificationService.fetchNotifications()
                    print("🔔 [NotificationView] Notifications fetched. Count: \(notificationService.notifications.count)")
                    print("🔔 [NotificationView] Grouped notifications count: \(notificationService.groupedNotifications.count)")
                }
            }
            .refreshable {
                await notificationService.fetchNotifications()
            }
        }
    }
    
    // MARK: - Test Functions
    
    #if DEBUG
    private func createTestNotifications() async {
        print("🔔 [NotificationView] Creating test notifications...")
        
        do {
            let session = try await SupabaseService.shared.client.auth.session
            let userId = session.user.id
            
            // Create a test like notification
            try await notificationService.createNotification(
                userId: userId,
                type: .like,
                title: "New Like",
                message: "Someone liked your review",
                data: NotificationData(
                    reviewId: "test-review-123",
                    likerName: "Test User",
                    reviewTitle: "Test Review"
                )
            )
            
            // Create a test comment notification
            try await notificationService.createNotification(
                userId: userId,
                type: .comment,
                title: "New Comment",
                message: "Someone commented on your review",
                data: NotificationData(
                    reviewId: "test-review-456",
                    commenterName: "Test Commenter",
                    commentContent: "Great review!"
                )
            )
            
            // Create a test follow notification
            try await notificationService.createNotification(
                userId: userId,
                type: .follow,
                title: "New Follower",
                message: "Someone started following you",
                data: NotificationData(
                    followerName: "Test Follower"
                )
            )
            
            print("🔔 [NotificationView] Test notifications created successfully")
            
            // Refresh the notifications list
            await notificationService.fetchNotifications()
            
        } catch {
            print("🔔 [NotificationView] Error creating test notifications: \(error)")
        }
    }
    #endif
    
    // MARK: - Loading View
    private var loadingView: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.5)
            
            Text("Loading notifications...")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Empty View
    private var emptyView: some View {
        VStack(spacing: 24) {
            Image(systemName: "bell.slash")
                .font(.system(size: 64, weight: .light))
                .foregroundColor(.gray.opacity(0.6))
            
            VStack(spacing: 12) {
                Text("No Notifications")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("You're all caught up! New notifications will appear here.")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Notifications List
    private var notificationsList: some View {
        // Use grouped notifications instead of individual ones
        let filteredNotifications = showOnlyFollowRequests ? 
            notificationService.groupedNotifications.filter { $0.type == .follow } : 
            notificationService.groupedNotifications
        
        return List {
            ForEach(filteredNotifications) { groupedNotification in
                GroupedNotificationRowView(groupedNotification: groupedNotification) {
                    // Handle notification tap using DeepLinkService
                    Task {
                        if !groupedNotification.isRead {
                            await notificationService.markGroupAsRead(groupedNotification.key)
                        }
                        handleGroupedNotificationTap(groupedNotification)
                    }
                } onDelete: {
                    Task {
                        await notificationService.deleteGroup(groupedNotification.key)
                    }
                }
            }
        }
        .listStyle(PlainListStyle())
    }
    
    // MARK: - Handle Grouped Notification Tap
    private func handleGroupedNotificationTap(_ groupedNotification: GroupedNotification) {
        print("🔔 [NotificationView] Tapped grouped notification: \(groupedNotification.type)")
        print("🔔 [NotificationView] Group count: \(groupedNotification.count)")
        print("🔔 [NotificationView] Latest notification data: \(groupedNotification.latestNotification?.data?.description ?? "nil")")
        
        // Use DeepLinkService to handle navigation with the latest notification
        if let latestNotification = groupedNotification.latestNotification {
            deepLinkService.navigateToNotification(latestNotification)
        }
        
        // Dismiss the notification view to allow deep link navigation
        presentationMode.wrappedValue.dismiss()
    }
}

// MARK: - Grouped Notification Row View
struct GroupedNotificationRowView: View {
    let groupedNotification: GroupedNotification
    let onTap: () -> Void
    let onDelete: () -> Void
    
    private var displayMessage: String {
        guard let notification = groupedNotification.latestNotification else {
            return "Notification"
        }
        let displayNames = NotificationService.shared.getDisplayNames(for: groupedNotification)
        switch groupedNotification.type {
        case .like:
            if let commentId = notification.data?.commentId, let commentContent = notification.data?.commentContent {
                return "\(displayNames) liked your comment: \(commentContent)"
            } else if let reviewTitle = notification.data?.reviewTitle {
                return "\(displayNames) liked your review: \(reviewTitle)"
            }
        case .comment:
            if let commentId = notification.data?.commentId, let commentContent = notification.data?.commentContent {
                return "\(displayNames) replied to your comment: \(commentContent)"
            } else if let reviewTitle = notification.data?.reviewTitle {
                return "\(displayNames) commented on your review: \(reviewTitle)"
            }
        case .follow:
            return "\(displayNames) requested to follow you."
        case .message, .listeningActivity:
            return notification.message
        }
        return notification.message
    }
    
    var body: some View {
        ZStack(alignment: .leading) {
            // Left accent bar for unread
            if !groupedNotification.isRead {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.primary)
                    .frame(width: 4)
                    .padding(.vertical, 8)
                    .padding(.leading, 2)
            }
            HStack(spacing: 16) {
                // Icon in a bordered circle
                ZStack {
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.15), lineWidth: 2)
                        .background(Circle().fill(Color(.systemBackground)))
                        .frame(width: 48, height: 48)
                    Image(systemName: groupedNotification.type.icon)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(.primary)
                    // Count badge
                    if groupedNotification.count > 1 {
                        VStack {
                            HStack {
                                Spacer()
                                Text("\(groupedNotification.count)")
                                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.primary)
                                    .clipShape(Capsule())
                                    .offset(x: 10, y: -10)
                            }
                            Spacer()
                        }
                    }
                }
                // Notification content
                VStack(alignment: .leading, spacing: 6) {
                    Text(groupedNotification.latestNotification?.title ?? "Notification")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                    Text(displayMessage)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(timeAgoString(from: groupedNotification.createdAt))
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(.secondary)
                        .padding(.top, 2)
                }
                Spacer()
            }
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.systemBackground))
                    .shadow(color: Color.primary.opacity(0.07), radius: 6, x: 0, y: 2)
            )
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .swipeActions(edge: .trailing) {
            Button("Delete", role: .destructive) { onDelete() }
            if !groupedNotification.isRead {
                Button("Mark as Read") {
                    Task { await NotificationService.shared.markGroupAsRead(groupedNotification.key) }
                }.tint(.gray)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: groupedNotification.isRead)
    }
    
    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Notification Row View
struct NotificationRowView: View {
    let notification: UserNotification
    let onTap: () -> Void
    let onDelete: () -> Void
    
    private var displayMessage: String {
        switch notification.type {
        case .like:
            if let commentId = notification.data?.commentId, let likerName = notification.data?.likerName, let commentContent = notification.data?.commentContent {
                return "\(likerName) liked your comment: \(commentContent)"
            } else if let reviewId = notification.data?.reviewId, let likerName = notification.data?.likerName, let reviewTitle = notification.data?.reviewTitle {
                return "\(likerName) liked your review: \(reviewTitle)"
            }
        case .comment:
            if let commentId = notification.data?.commentId, let commenterName = notification.data?.commenterName, let commentContent = notification.data?.commentContent {
                return "\(commenterName) replied to your comment: \(commentContent)"
            } else if let reviewId = notification.data?.reviewId, let commenterName = notification.data?.commenterName, let commentContent = notification.data?.commentContent {
                return "\(commenterName) commented on your review: \(commentContent)"
            }
        default:
            break
        }
        return notification.message
    }
    
    var body: some View {
        HStack(spacing: 12) {
            // Notification icon
            ZStack {
                Circle()
                    .fill(iconBackgroundColor)
                    .frame(width: 40, height: 40)
                
                Image(systemName: notification.type.icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
            }
            
            // Notification content
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(notification.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    Spacer()
                    
                    Text(timeAgoString(from: notification.createdAt))
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                
                Text(displayMessage)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            
            // Unread indicator
            if !notification.isRead {
                Circle()
                    .fill(Color.blue)
                    .frame(width: 8, height: 8)
            }
        }
        .padding(.vertical, 8)
        .background(notification.isRead ? Color.clear : Color.blue.opacity(0.05))
        .contentShape(Rectangle())
        .onTapGesture {
            onTap()
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", role: .destructive) {
                onDelete()
            }
            
            if !notification.isRead {
                Button("Mark as Read") {
                    Task {
                        await NotificationService.shared.markAsRead(notification.id)
                    }
                }
                .tint(.blue)
            }
        }
    }
    
    private var iconBackgroundColor: Color {
        switch notification.type {
        case .like:
            return .red
        case .comment:
            return .blue
        case .follow:
            return .green
        case .message:
            return .purple
        case .listeningActivity:
            return .orange
        }
    }
    
    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Preview
struct NotificationView_Previews: PreviewProvider {
    static var previews: some View {
        NotificationView()
            .environmentObject(DeepLinkService.shared)
    }
} 
