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
                    VStack {
                        HStack {
                            Toggle(isOn: $showOnlyFollowRequests) {
                                Text("Show only follow requests")
                                    .font(.subheadline)
                            }
                            .toggleStyle(SwitchToggleStyle())
                            .padding([.top, .horizontal])
                        }
                        notificationsList
                    }
                }
            }
            .navigationTitle("Notifications")
            .navigationBarTitleDisplayMode(.large)
            .navigationBarItems(
                leading: Button("Close") {
                    presentationMode.wrappedValue.dismiss()
                },
                trailing: Menu {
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
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title2)
                }
            )
            .onAppear {
                Task {
                    await notificationService.fetchNotifications()
                }
            }
            .refreshable {
                await notificationService.fetchNotifications()
            }
        }
    }
    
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
        // Sort: follow requests first, then others by createdAt descending
        let sortedNotifications = notificationService.notifications
            .sorted { lhs, rhs in
                if lhs.type == .follow && rhs.type != .follow { return true }
                if lhs.type != .follow && rhs.type == .follow { return false }
                return lhs.createdAt > rhs.createdAt
            }
        let filteredNotifications = showOnlyFollowRequests ? sortedNotifications.filter { $0.type == .follow } : sortedNotifications
        return List {
            ForEach(filteredNotifications) { notification in
                NotificationRowView(notification: notification) {
                    // Handle notification tap using DeepLinkService
                    Task {
                        if !notification.isRead {
                            await notificationService.markAsRead(notification.id)
                        }
                        handleNotificationTap(notification)
                    }
                } onDelete: {
                    Task {
                        await notificationService.deleteNotification(notification.id)
                    }
                }
            }
        }
        .listStyle(PlainListStyle())
    }
    
    // MARK: - Handle Notification Tap
    private func handleNotificationTap(_ notification: UserNotification) {
        print("🔔 [NotificationView] Tapped notification: \(notification.type)")
        print("🔔 [NotificationView] Notification data: \(notification.data?.description ?? "nil")")
        
        // Use DeepLinkService to handle navigation
        deepLinkService.navigateToNotification(notification)
        
        // Dismiss the notification view to allow deep link navigation
        presentationMode.wrappedValue.dismiss()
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
