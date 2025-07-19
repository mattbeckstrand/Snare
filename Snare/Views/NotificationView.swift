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
                                .appTextStyle(.largeTitle)
                                .appForeground(AppColors.primary)
                            Spacer()
                        }
                        .padding(.horizontal)
                        .padding(.top, 16) // Increased top padding
                        .padding(.bottom, 2)
                        // Toggle
                        HStack {
                            Toggle(isOn: $showOnlyFollowRequests) {
                                Text("Show only follow requests")
                                    .appTextStyle(.secondary)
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
                .appTextStyle(.body)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Empty View
    private var emptyView: some View {
        VStack(spacing: 24) {
            Image(systemName: "bell.slash")
                .appTextStyle(.display)
                .appForeground(AppColors.secondary.opacity(0.6))
            
            VStack(spacing: 12) {
                Text("No Notifications")
                    .appTextStyle(.title)
                    .appForeground(AppColors.primary)
                
                Text("You're all caught up! New notifications will appear here.")
                    .appTextStyle(.body)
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
        let displayNames = getDisplayNames(for: groupedNotification)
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
            // Left accent bar for unread
            if !groupedNotification.isRead {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.primary)
                    .frame(width: 4)
                    .padding(.vertical, 8)
                    .padding(.leading, 2)
            }
            NotificationContentView(groupedNotification: groupedNotification)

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

    private func getDisplayNames(for groupedNotification: GroupedNotification) -> String {
        let notifications = groupedNotification.notifications.sorted { $0.createdAt > $1.createdAt }
        let names: [String] = {
            switch groupedNotification.type {
            case .like: return notifications.compactMap { $0.data?.likerName }
            case .comment: return notifications.compactMap { $0.data?.commenterName }
            case .follow: return notifications.compactMap { $0.data?.followerName }
            case .repost: return notifications.compactMap { $0.data?.reposterName }
            default: return []
            }
        }()
        // Remove duplicates while preserving order
        var uniqueNames: [String] = []
        var seen = Set<String>()
        for name in names {
            if !seen.contains(name) {
                uniqueNames.append(name)
                seen.insert(name)
            }
        }
        if uniqueNames.count == 1 {
            return uniqueNames.first ?? "Someone"
        } else if uniqueNames.count == 2 {
            return "\(uniqueNames[0]) and \(uniqueNames[1])"
        } else if uniqueNames.count == 3 {
            return "\(uniqueNames[0]), \(uniqueNames[1]), and \(uniqueNames[2])"
        } else if uniqueNames.count > 3 {
            return "\(uniqueNames[0]), \(uniqueNames[1]), and \(uniqueNames.count - 2) others"
        }
        return "Someone"
    }

    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

struct NotificationContentView: View {
    let groupedNotification: GroupedNotification

    private var displayMessage: String {
        guard let notification = groupedNotification.latestNotification else { return "Notification" }
        let displayNames = getDisplayNames(for: groupedNotification)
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

    private func getDisplayNames(for groupedNotification: GroupedNotification) -> String {
        let notifications = groupedNotification.notifications.sorted { $0.createdAt > $1.createdAt }
        let names: [String] = {
            switch groupedNotification.type {
            case .like: return notifications.compactMap { $0.data?.likerName }
            case .comment: return notifications.compactMap { $0.data?.commenterName }
            case .follow: return notifications.compactMap { $0.data?.followerName }
            case .repost: return notifications.compactMap { $0.data?.reposterName }
            default: return []
            }
        }()
        // Remove duplicates while preserving order
        var uniqueNames: [String] = []
        var seen = Set<String>()
        for name in names {
            if !seen.contains(name) {
                uniqueNames.append(name)
                seen.insert(name)
            }
        }
        if uniqueNames.count == 1 {
            return uniqueNames.first ?? "Someone"
        } else if uniqueNames.count == 2 {
            return "\(uniqueNames[0]) and \(uniqueNames[1])"
        } else if uniqueNames.count == 3 {
            return "\(uniqueNames[0]), \(uniqueNames[1]), and \(uniqueNames[2])"
        } else if uniqueNames.count > 3 {
            return "\(uniqueNames[0]), \(uniqueNames[1]), and \(uniqueNames.count - 2) others"
        }
        return "Someone"
    }

    var body: some View {
        HStack(spacing: 16) {
            AvatarStack(groupedNotification: groupedNotification)
                .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 4) {
                Text(displayMessage)
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(3)
                
                Text(timeAgoString(from: groupedNotification.createdAt))
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
        }
    }

    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

struct AvatarStack: View {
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
                ProfileAvatar(avatarUrl: uniqueAvatarUrls.first ?? nil, size: 48)
            } else if uniqueAvatarUrls.count == 2 {
                // Two overlapping avatars
                ProfileAvatar(avatarUrl: uniqueAvatarUrls[1], size: 32)
                    .offset(x: 12, y: 8)
                ProfileAvatar(avatarUrl: uniqueAvatarUrls[0], size: 32)
                    .offset(x: -12, y: -8)
            } else if uniqueAvatarUrls.count > 2 {
                // Three overlapping avatars
                ProfileAvatar(avatarUrl: uniqueAvatarUrls[2], size: 28)
                    .offset(x: 16, y: 12)
                ProfileAvatar(avatarUrl: uniqueAvatarUrls[1], size: 28)
                    .offset(x: 0, y: 8)
                ProfileAvatar(avatarUrl: uniqueAvatarUrls[0], size: 28)
                    .offset(x: -16, y: 4)
            } else {
                // Fallback for no avatars
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 48, height: 48)
                    .overlay(
                        Image(systemName: "person.fill")
                            .foregroundColor(.gray)
                            .font(.system(size: 20))
                    )
            }
        }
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
                    .appTextStyle(.body)
                    .foregroundColor(.white)
            }
            
            // Notification content
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(notification.title)
                        .appTextStyle(.body)
                        .foregroundColor(.primary)
                    
                    Spacer()
                    
                    Text(timeAgoString(from: notification.createdAt))
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                }
                
                Text(displayMessage)
                    .appTextStyle(.secondary)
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
