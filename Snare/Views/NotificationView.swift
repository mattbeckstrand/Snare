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
                        // Enhanced header with Instagram/X style
                        headerView
                        
                        // Enhanced toggle with better styling - always show the toggle
                        toggleView
                        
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
            #if DEBUG
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Test") {
                        Task {
                            await createTestNotifications()
                        }
                    }
                    .font(.caption)
                }
            }
            #endif
        }
    }
    
    // MARK: - Enhanced Header View
    private var headerView: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Notifications")
                    .font(.system(size: 28, weight: .bold, design: .default))
                    .foregroundColor(.primary)
                Spacer()
                
                // Add settings button like Instagram
                Button(action: {
                    // TODO: Open notification settings
                }) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.primary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 8)
            
            // Divider line
            Rectangle()
                .fill(Color(.systemGray5))
                .frame(height: 0.5)
        }
    }
    
    // MARK: - Enhanced Toggle View
    private var toggleView: some View {
        VStack(spacing: 0) {
            HStack {
                Toggle(isOn: $showOnlyFollowRequests) {
                    HStack(spacing: 8) {
                        Image(systemName: "person.badge.plus")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.primary)
                        Text("Follow requests only")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.primary)
                    }
                }
                .toggleStyle(SwitchToggleStyle(tint: .blue))
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            
            // Divider line
            Rectangle()
                .fill(Color(.systemGray5))
                .frame(height: 0.5)
        }
    }
    
    // MARK: - Test Functions
    
    #if DEBUG
    private func createTestNotifications() async {
        print("🔔 [NotificationView] Creating test notifications...")
        
        do {
            let session = try await SupabaseService.shared.client.auth.session
            let userId = session.user.id
            
            // Create a test like notification with complete data
            try await notificationService.createNotification(
                userId: userId,
                type: .like,
                title: "New Like",
                message: "Test User liked your review",
                data: NotificationData(
                    reviewId: "test-review-123",
                    likerId: UUID(), // Add required likerId
                    likerName: "Test User",
                    likerAvatarUrl: nil,
                    reviewTitle: "Test Review",
                    reviewType: "album"
                )
            )
            
            // Create a test comment notification with complete data
            try await notificationService.createNotification(
                userId: userId,
                type: .comment,
                title: "New Comment",
                message: "Test Commenter commented on your review",
                data: NotificationData(
                    reviewId: "test-review-456",
                    commentId: UUID(), // Add required commentId
                    commenterId: UUID(), // Add required commenterId
                    commenterName: "Test Commenter",
                    commenterAvatarUrl: nil,
                    reviewTitle: "Test Review",
                    reviewType: "album",
                    commentContent: "Great review!"
                )
            )
            
            // Create a test follow notification with complete data
            try await notificationService.createNotification(
                userId: userId,
                type: .follow,
                title: "New Follower",
                message: "Test Follower started following you",
                data: NotificationData(
                    followerId: UUID(), // Add required followerId
                    followerName: "Test Follower",
                    followerAvatarUrl: nil
                )
            )
            
            // Create a test repost notification with complete data
            try await notificationService.createNotification(
                userId: userId,
                type: .repost,
                title: "New Repost",
                message: "Test Reposter reposted your content",
                data: NotificationData(
                    reposterId: UUID(), // Add required reposterId
                    reposterName: "Test Reposter",
                    reposterAvatarUrl: nil,
                    contentId: UUID(), // Add required contentId
                    contentType: "review",
                    contentTitle: "Test Review"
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
                .font(.system(size: 60, weight: .light))
                .foregroundColor(.secondary.opacity(0.6))
            
            VStack(spacing: 12) {
                Text("No Notifications")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("You're all caught up! New notifications will appear here.")
                    .font(.system(size: 16, weight: .medium))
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
                EnhancedGroupedNotificationRowView(groupedNotification: groupedNotification) {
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
        .background(Color(.systemGroupedBackground))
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

// MARK: - Enhanced Grouped Notification Row View
struct EnhancedGroupedNotificationRowView: View {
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
        case .repost:
            if let contentTitle = notification.data?.contentTitle {
                return "\(displayNames) reposted your \"\(contentTitle)\""
            } else {
                return "\(displayNames) reposted your content."
            }
        case .message, .listeningActivity:
            return notification.message
        }
        return notification.message
    }
    
    var body: some View {
        ZStack(alignment: .leading) {
            // Left accent bar for unread (Instagram style)
            if !groupedNotification.isRead {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.blue)
                    .frame(width: 4)
                    .padding(.vertical, 8)
                    .padding(.leading, 4)
            }
            
            EnhancedNotificationContentView(groupedNotification: groupedNotification)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 0)
                        .fill(Color(.systemBackground))
                )
        }
        .contentShape(Rectangle())
        .onAppear {
            if !groupedNotification.isRead {
                Task { await NotificationService.shared.markGroupAsRead(groupedNotification.key) }
            }
        }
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

// MARK: - Enhanced Notification Content View
struct EnhancedNotificationContentView: View {
    let groupedNotification: GroupedNotification

    private var displayMessage: String {
        guard let notification = groupedNotification.latestNotification else { return "Notification" }
        let displayNames = NotificationService.shared.getDisplayNames(for: groupedNotification)
        switch groupedNotification.type {
        case .like:
            if let commentId = notification.data?.commentId {
                // Like on a comment
                if let commentContent = notification.data?.commentContent {
                    let truncatedContent = commentContent.count > 50 ? String(commentContent.prefix(50)) + "..." : commentContent
                    return "\(displayNames) liked your comment: \"\(truncatedContent)\""
                } else {
                    return "\(displayNames) liked your comment."
                }
            } else if let reviewTitle = notification.data?.reviewTitle {
                // Like on a review
                return "\(displayNames) liked your review of \"\(reviewTitle)\""
            } else {
                return "\(displayNames) liked your review."
            }
        case .comment:
            if let commentContent = notification.data?.commentContent {
                let truncatedContent = commentContent.count > 50 ? String(commentContent.prefix(50)) + "..." : commentContent
                return "\(displayNames) commented: \"\(truncatedContent)\""
            } else {
                return "\(displayNames) commented on your review."
            }
        case .follow:
            return "\(displayNames) started following you."
        case .repost:
            if let contentTitle = notification.data?.contentTitle {
                return "\(displayNames) reposted your \"\(contentTitle)\""
            } else {
                return "\(displayNames) reposted your content."
            }
        default:
            return notification.message
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            // Enhanced avatar stack
            EnhancedAvatarStack(groupedNotification: groupedNotification)
                .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 4) {
                // Main notification text
                Text(displayMessage)
                    .font(.system(size: 15, weight: .regular))
                    .lineLimit(3)
                    .foregroundColor(.primary)
                
                // Time ago
                Text(timeAgoString(from: groupedNotification.createdAt))
                    .font(.system(size: 13, weight: .regular))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Action button for follow requests
            if groupedNotification.type == .follow {
                Button("Follow") {
                    // TODO: Implement follow action
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.blue)
                .cornerRadius(16)
            }
        }
    }

    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Enhanced Avatar Stack
struct EnhancedAvatarStack: View {
    let groupedNotification: GroupedNotification
    
    private var avatarUrls: [String?] {
        let notifications = groupedNotification.notifications.sorted { $0.createdAt > $1.createdAt }
        let urls: [String?]
        switch groupedNotification.type {
        case .like:
            urls = notifications.map { $0.data?.likerAvatarUrl }
        case .comment:
            urls = notifications.map { $0.data?.commenterAvatarUrl }
        case .follow:
            urls = notifications.map { $0.data?.followerAvatarUrl }
        case .repost:
            urls = notifications.map { $0.data?.reposterAvatarUrl }
        default:
            urls = [nil]
        }
        
        // Debug logging
        print("[DEBUG] AvatarStack - Type: \(groupedNotification.type), URLs: \(urls)")
        return urls
    }
    
    private var uniqueAvatarUrls: [String?] {
        // Remove duplicates while preserving order
        var seen = Set<String>()
        return avatarUrls.filter { url in
            guard let url = url else { return true }
            if seen.contains(url) {
                return false
            } else {
                seen.insert(url)
                return true
            }
        }
    }

    var body: some View {
        ZStack {
            if uniqueAvatarUrls.count == 1 {
                ProfileAvatar(avatarUrl: uniqueAvatarUrls.first ?? nil, size: 44)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22)
                            .stroke(Color(.systemGray5), lineWidth: 1)
                    )
            } else if uniqueAvatarUrls.count == 2 {
                // Two overlapping avatars
                ProfileAvatar(avatarUrl: uniqueAvatarUrls[1], size: 32)
                    .offset(x: 8, y: 6)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color(.systemGray5), lineWidth: 1)
                    )
                ProfileAvatar(avatarUrl: uniqueAvatarUrls[0], size: 32)
                    .offset(x: -8, y: -6)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color(.systemGray5), lineWidth: 1)
                    )
            } else if uniqueAvatarUrls.count > 2 {
                // Three overlapping avatars
                ProfileAvatar(avatarUrl: uniqueAvatarUrls[2], size: 28)
                    .offset(x: 12, y: 10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color(.systemGray5), lineWidth: 1)
                    )
                ProfileAvatar(avatarUrl: uniqueAvatarUrls[1], size: 28)
                    .offset(x: 0, y: 6)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color(.systemGray5), lineWidth: 1)
                    )
                ProfileAvatar(avatarUrl: uniqueAvatarUrls[0], size: 28)
                    .offset(x: -12, y: 2)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color(.systemGray5), lineWidth: 1)
                    )
            } else {
                // Fallback for no avatars
                Circle()
                    .fill(Color(.systemGray5))
                    .frame(width: 44, height: 44)
                    .overlay(
                        Image(systemName: "person.fill")
                            .foregroundColor(.secondary)
                            .font(.system(size: 20))
                    )
            }
        }
    }
}

// MARK: - Legacy Components (keeping for compatibility)
struct GroupedNotificationRowView: View {
    let groupedNotification: GroupedNotification
    let onTap: () -> Void
    let onDelete: () -> Void
    
    var body: some View {
        EnhancedGroupedNotificationRowView(
            groupedNotification: groupedNotification,
            onTap: onTap,
            onDelete: onDelete
        )
    }
}

struct NotificationContentView: View {
    let groupedNotification: GroupedNotification

    var body: some View {
        EnhancedNotificationContentView(groupedNotification: groupedNotification)
    }
}

struct AvatarStack: View {
    let groupedNotification: GroupedNotification
    
    var body: some View {
        EnhancedAvatarStack(groupedNotification: groupedNotification)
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
        case .repost:
            if let reposterName = notification.data?.reposterName, let contentTitle = notification.data?.contentTitle {
                return "\(reposterName) reposted your \"\(contentTitle)\""
            } else if let reposterName = notification.data?.reposterName {
                return "\(reposterName) reposted your content."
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
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.primary)
                    
                    Spacer()
                    
                    Text(timeAgoString(from: notification.createdAt))
                        .font(.system(size: 13, weight: .regular))
                        .foregroundColor(.secondary)
                }
                
                Text(displayMessage)
                    .font(.system(size: 14, weight: .regular))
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
        case .repost:
            return .blue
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
