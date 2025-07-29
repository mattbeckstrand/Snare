import SwiftUI

// MARK: - Follow Request Action
enum FollowRequestAction {
    case accept
    case reject
}

struct NotificationView: View {
    @StateObject private var notificationService = NotificationService.shared
    @EnvironmentObject var deepLinkService: DeepLinkService
    @Environment(\.presentationMode) private var presentationMode
    @State private var showOnlyFollowRequests = false
    @State private var showNotificationSettings = false
    @EnvironmentObject var authViewModel: AuthViewModel
    
    // State for profile navigation within NotificationView
    @State private var selectedProfileId: UUID? = nil
    @State private var showProfileView = false
    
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
                // Clear the app badge when notifications are opened
                PushNotificationService.shared.clearBadge()
                
                // Subscribe to real-time notifications
                notificationService.subscribeToNotifications()
                
                Task {
                    await notificationService.fetchNotifications()
                }
            }
            .onDisappear {
                // Unsubscribe from real-time notifications when view disappears
                notificationService.unsubscribeFromNotifications()
            }
            .refreshable {
                await notificationService.fetchNotifications()
            }
            .sheet(isPresented: $showNotificationSettings) {
                NotificationSettingsSheet(
                    showOnlyFollowRequests: $showOnlyFollowRequests,
                    onClearAll: {
                        Task {
                            await notificationService.clearAllNotifications()
                        }
                    }
                )
            }
            .fullScreenCover(isPresented: $showProfileView) {
                if let profileId = selectedProfileId {
                    
                    UserProfileView(
                        userID: profileId,
                        showCustomNavBar: true,
                        sourceTab: 3 // Profile/Notifications tab
                    )
                    .environmentObject(authViewModel)
                } else {
                
                }
            }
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
                
                // Add test button for social notifications
                Button(action: {
                    Task {
                        await testSocialNotification()
                    }
                }) {
                    Image(systemName: "bell.badge")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.primary)
                }
                
                // Add settings button like Instagram
                Button(action: {
                    showNotificationSettings = true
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
        
        // Filter out notifications with no meaningful content
        let validNotifications = filteredNotifications.filter { groupedNotification in
            return hasMeaningfulContent(groupedNotification)
        }
        
        print("🔔 [NotificationView] Total notifications: \(filteredNotifications.count)")
        print("🔔 [NotificationView] Valid notifications: \(validNotifications.count)")
        for (index, notification) in validNotifications.enumerated() {
            print("🔔 [NotificationView] Notification \(index): type=\(notification.type), key=\(notification.key)")
            if let latest = notification.latestNotification {
                print("🔔 [NotificationView]   Latest: \(latest.type), followerId=\(latest.data?.followerId?.uuidString ?? "nil")")
            }
        }
        
        // Wrap everything in a common container to ensure same return type
        return Group {
            if validNotifications.isEmpty {
                // Show empty state if no valid notifications after filtering
                VStack(spacing: 24) {
                    Image(systemName: "bell.slash")
                        .font(.system(size: 60, weight: .light))
                        .foregroundColor(.secondary.opacity(0.6))
                    
                    VStack(spacing: 12) {
                        Text(showOnlyFollowRequests ? "No Follow Requests" : "No Valid Notifications")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.primary)
                        
                        Text(showOnlyFollowRequests ? 
                             "You don't have any pending follow requests." : 
                             "All notifications have been cleared or are invalid.")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Show notifications list
                List {
                    ForEach(validNotifications) { groupedNotification in
                        EnhancedGroupedNotificationRowView(
                            groupedNotification: groupedNotification,
                            onTap: {
                                // Handle notification tap using DeepLinkService
                                Task {
                                    if !groupedNotification.isRead {
                                        await notificationService.markGroupAsRead(groupedNotification.key)
                                    }
                                    handleGroupedNotificationTap(groupedNotification)
                                }
                            },
                            onDelete: {
                                Task {
                                    await notificationService.deleteGroup(groupedNotification.key)
                                }
                            },
                            authViewModel: authViewModel,
                            notificationService: notificationService
                        )
                    }
                }
                .listStyle(PlainListStyle())
                .background(Color(.systemGroupedBackground))
            }
        }
    }
    
    // MARK: - Check for Meaningful Content
    private func hasMeaningfulContent(_ groupedNotification: GroupedNotification) -> Bool {
        guard let latestNotification = groupedNotification.latestNotification else {
            return false
        }
        
        // Check if we have valid user names (not "Someone")
        let displayNames = NotificationService.shared.getDisplayNames(for: groupedNotification)
        if displayNames == "Someone" {
            return false
        }
        
        // Check for meaningful content based on notification type
        switch groupedNotification.type {
        case .like:
            // For likes, check if we have review title or comment content
            if let reviewTitle = latestNotification.data?.reviewTitle, !reviewTitle.isEmpty {
                return true
            }
            if let commentContent = latestNotification.data?.commentContent, !commentContent.isEmpty {
                return true
            }
            return false
            
        case .comment:
            // For comments, check if we have comment content or review title
            if let commentContent = latestNotification.data?.commentContent, !commentContent.isEmpty {
                return true
            }
            if let reviewTitle = latestNotification.data?.reviewTitle, !reviewTitle.isEmpty {
                return true
            }
            return false
            
        case .follow:
            // Follow notifications are always meaningful if we have valid names
            return displayNames != "Someone"
            
        case .repost:
            // For reposts, check if we have content title
            if let contentTitle = latestNotification.data?.contentTitle, !contentTitle.isEmpty {
                return true
            }
            return false
            
        case .message, .listeningActivity:
            // These are always meaningful if we have valid names
            return displayNames != "Someone"
        }
    }
    
    // MARK: - Handle Grouped Notification Tap
    private func handleGroupedNotificationTap(_ groupedNotification: GroupedNotification) {
        // Use DeepLinkService to handle navigation with the latest notification
        if let latestNotification = groupedNotification.latestNotification {
            print("🔗 [NotificationView] Tapping notification: \(latestNotification.type)")
            print("🔗 [NotificationView] Review ID: \(latestNotification.data?.reviewId ?? "nil")")
            print("🔗 [NotificationView] Comment ID: \(latestNotification.data?.commentId?.uuidString ?? "nil")")
            print("🔗 [NotificationView] Content Type: \(latestNotification.data?.contentType ?? "nil")")
            print("🔗 [NotificationView] Follower ID: \(latestNotification.data?.followerId?.uuidString ?? "nil")")
            print("🔗 [NotificationView] Notification data: \(latestNotification.data?.description ?? "nil")")
            
            // Handle follow notifications differently - present profile view directly
            if latestNotification.type == .follow {
                print("🔗 [NotificationView] Processing follow notification")
                if let followerId = latestNotification.data?.followerId {
                    print("🔗 [NotificationView] Found follower ID: \(followerId)")
                    print("🔗 [NotificationView] Setting selectedProfileId to: \(followerId)")
                    selectedProfileId = followerId
                    print("🔗 [NotificationView] Setting showProfileView to true")
                    showProfileView = true
                    print("🔗 [NotificationView] Follow notification handled successfully")
                } else {
                    print("❌ [NotificationView] No follower ID found in follow notification")
                    print("❌ [NotificationView] Notification data: \(latestNotification.data?.description ?? "nil")")
                }
            } else if latestNotification.type == .like {
                // Handle all like notifications - show the detail view
                if let reviewId = latestNotification.data?.reviewId {
                    print("🔗 [NotificationView] Like notification - showing detail view: \(reviewId)")
                    print("🔗 [NotificationView] Content type: \(latestNotification.data?.contentType ?? "unknown")")
                    print("🔗 [NotificationView] Comment ID: \(latestNotification.data?.commentId?.uuidString ?? "nil")")
                    
                    // Switch to appropriate tab before navigating
                    switchToAppropriateTab(for: latestNotification)
                    
                    // Navigate to the detail view (review or discovery)
                    deepLinkService.navigateToNotification(latestNotification)
                    
                    // Don't dismiss the notification view - let it stay open
                    print("🔗 [NotificationView] Like notification navigation completed - NotificationView remains open")
                } else {
                    print("❌ [NotificationView] Like notification missing review ID")
                }
            } else if latestNotification.type == .comment {
                // Handle comment notifications based on whether it's a reply or a comment on content
                if let commentId = latestNotification.data?.commentId,
                   let reviewId = latestNotification.data?.reviewId {
                    // This could be either a direct comment on the review or a reply to a comment
                    // The DeepLinkService will determine the appropriate navigation based on the comment's parentId
                    print("🔗 [NotificationView] Comment notification with commentId - letting DeepLinkService determine navigation")
                    // Switch to appropriate tab before navigating
                    switchToAppropriateTab(for: latestNotification)
                    
                    // Navigate using DeepLinkService which will determine if it's a direct comment or reply
                    deepLinkService.navigateToNotification(latestNotification)
                    
                    // Don't dismiss the notification view - let it stay open
                    print("🔗 [NotificationView] Comment notification navigation completed - NotificationView remains open")
                } else if let reviewId = latestNotification.data?.reviewId {
                    // This is a comment on a review/discovery - show the parent content
                    print("🔗 [NotificationView] Comment on content - showing parent content: \(reviewId)")
                    // Switch to appropriate tab before navigating
                    switchToAppropriateTab(for: latestNotification)
                    
                    // Navigate to the parent content
                    deepLinkService.navigateToNotification(latestNotification)
                    
                    // Don't dismiss the notification view - let it stay open
                    print("🔗 [NotificationView] Comment on content navigation completed - NotificationView remains open")
                } else {
                    print("❌ [NotificationView] Comment notification missing required data")
                }
            } else {
                // For all other notifications (repost, message, listeningActivity), use the deep link service
                // Switch to appropriate tab before navigating (like push notifications do)
                switchToAppropriateTab(for: latestNotification)
                
                // Navigate immediately like push notifications do
                deepLinkService.navigateToNotification(latestNotification)
                
                // Don't dismiss the notification view - let it stay open
                print("🔗 [NotificationView] Other notification navigation completed - NotificationView remains open")
            }
        } else {
            print("❌ [NotificationView] No latest notification found in group")
        }
    }
    
    // MARK: - Switch to Appropriate Tab
    private func switchToAppropriateTab(for notification: UserNotification) {
        // Determine which tab to switch to based on notification type
        let targetTab: Int
        
        switch notification.type {
        case .like, .comment, .repost:
            // These notifications typically lead to content (reviews/discoveries)
            // which are best viewed from the Home tab
            targetTab = 0 // Home tab
        case .follow:
            // Follow notifications lead to user profiles
            // which can be viewed from any tab, but Home is most appropriate
            targetTab = 0 // Home tab
        case .message:
            // Message notifications should go to Friends tab
            targetTab = 2 // Friends tab
        case .listeningActivity:
            // Listening activity notifications should go to Home tab
            targetTab = 0 // Home tab
        }
        
        // Switch to the appropriate tab using NotificationCenter
        NotificationCenter.default.post(
            name: NSNotification.Name("SwitchToTab"),
            object: nil,
            userInfo: ["tabIndex": targetTab]
        )
        
        print("🔗 [NotificationView] Switching to tab \(targetTab) for notification type: \(notification.type)")
    }
}

// MARK: - Notification Settings Sheet
struct NotificationSettingsSheet: View {
    @Binding var showOnlyFollowRequests: Bool
    let onClearAll: () -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var showClearAllConfirmation = false
    
    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Filter Notifications")) {
                    Toggle(isOn: $showOnlyFollowRequests) {
                        HStack(spacing: 12) {
                            Image(systemName: "person.badge.plus")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.blue)
                                .frame(width: 24)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Follow Requests Only")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.primary)
                                Text("Show only follow request notifications")
                                    .font(.system(size: 14, weight: .regular))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .toggleStyle(SwitchToggleStyle(tint: .blue))
                }
                
                Section(header: Text("Actions")) {
                    Button(action: {
                        showClearAllConfirmation = true
                    }) {
                        HStack(spacing: 12) {
                            Image(systemName: "trash")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.red)
                                .frame(width: 24)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Clear All Notifications")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.red)
                                Text("Delete all notifications permanently")
                                    .font(.system(size: 14, weight: .regular))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Notification Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        }
        .alert("Clear All Notifications", isPresented: $showClearAllConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Clear All", role: .destructive) {
                onClearAll()
                presentationMode.wrappedValue.dismiss()
            }
        } message: {
            Text("This will permanently delete all your notifications. This action cannot be undone.")
        }
    }
}

// MARK: - Enhanced Grouped Notification Row View
struct EnhancedGroupedNotificationRowView: View {
    let groupedNotification: GroupedNotification
    let onTap: () -> Void
    let onDelete: () -> Void
    let authViewModel: AuthViewModel
    let notificationService: NotificationService
    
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
            // Check if this is a follow request for a private account
            let isPrivateRequest = groupedNotification.notifications.contains { notification in
                notification.title == "New Follow Request"
            }
            
            if isPrivateRequest {
                return "\(displayNames) requested to follow you."
            } else {
                return "\(displayNames) started following you."
            }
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
    @EnvironmentObject var authViewModel: AuthViewModel
    @StateObject private var notificationService = NotificationService.shared
    @State private var isAccepting = false
    @State private var isRejecting = false
    @State private var isFollowingBack = false
    @State private var followBackStatus: RelationshipStatus = .notFollowing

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
            // Check if this is a follow request for a private account
            let isPrivateRequest = groupedNotification.notifications.contains { notification in
                notification.title == "New Follow Request"
            }
            
            if isPrivateRequest {
                return "\(displayNames) requested to follow you."
            } else {
                return "\(displayNames) started following you."
            }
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
            
            // Action buttons for follow notifications
            if groupedNotification.type == .follow {
                if isFollowRequestForPrivateAccount(groupedNotification) {
                    // Accept/Reject buttons for private account follow requests
                HStack(spacing: 12) {
                    Button(action: {
                        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                        impactFeedback.impactOccurred()
                        isAccepting = true
                        Task {
                            await handleFollowRequestAction(
                                groupedNotification: groupedNotification, 
                                action: .accept,
                                authViewModel: authViewModel,
                                notificationService: notificationService
                            )
                            isAccepting = false
                        }
                    }) {
                        if isAccepting {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: "checkmark")
                                .font(.system(size: 16, weight: .bold))
                        }
                    }
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
                    .background(Color.green)
                    .clipShape(Circle())
                    .buttonStyle(PlainButtonStyle())
                    .scaleEffect(isAccepting ? 0.9 : 1.0)
                    .animation(.easeInOut(duration: 0.1), value: isAccepting)
                    .contentShape(Circle())
                    .disabled(isAccepting || isRejecting)
                    
                    Button(action: {
                        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                        impactFeedback.impactOccurred()
                        isRejecting = true
                        Task {
                            await handleFollowRequestAction(
                                groupedNotification: groupedNotification, 
                                action: .reject,
                                authViewModel: authViewModel,
                                notificationService: notificationService
                            )
                            isRejecting = false
                        }
                    }) {
                        if isRejecting {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .bold))
                        }
                    }
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
                    .background(Color.red)
                    .clipShape(Circle())
                    .buttonStyle(PlainButtonStyle())
                    .scaleEffect(isRejecting ? 0.9 : 1.0)
                    .animation(.easeInOut(duration: 0.1), value: isRejecting)
                    .contentShape(Circle())
                    .disabled(isAccepting || isRejecting)
                }
                } else {
                    // Follow back button for regular follow notifications (public accounts)
                    if followBackStatus == .notFollowing && !isFollowingBack {
                        Button(action: {
                            let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                            impactFeedback.impactOccurred()
                            Task {
                                await handleFollowBack(groupedNotification: groupedNotification)
                            }
                        }) {
                            if isFollowingBack {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(0.8)
                            } else {
                                Text("Follow Back")
                                    .font(.system(size: 13, weight: .medium))
                            }
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.blue)
                        .cornerRadius(16)
                        .buttonStyle(PlainButtonStyle())
                        .scaleEffect(isFollowingBack ? 0.95 : 1.0)
                        .animation(.easeInOut(duration: 0.1), value: isFollowingBack)
                        .disabled(isFollowingBack)
                    } else if followBackStatus == .following {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .medium))
                            Text("Following")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .foregroundColor(.secondary)
                    }
                }
            }
        }
        .onAppear {
            // Load follow back status for regular follow notifications
            if groupedNotification.type == .follow && !isFollowRequestForPrivateAccount(groupedNotification) {
                Task {
                    await loadFollowBackStatus()
                }
            }
        }
    }

    private func loadFollowBackStatus() async {
        guard let followerId = groupedNotification.latestNotification?.data?.followerId else { return }

        do {
            // Use RelationshipService to check if the current user already follows the follower.
            let status = try await RelationshipService.shared.getRelationshipStatus(for: followerId)
            await MainActor.run {
                self.followBackStatus = status
            }
        } catch {
            print("Failed to load follow back status: \(error)")
        }
    }
    
    private func handleFollowBack(groupedNotification: GroupedNotification) async {
        guard let followerId = groupedNotification.latestNotification?.data?.followerId else { return }
        
        isFollowingBack = true
        
        do {
            // Check if the follower has a private account
            let followerProfile = try await SupabaseService.shared.client
                .from("profiles")
                .select()
                .eq("id", value: followerId.uuidString)
                .single()
                .execute()
                .value as Profile
            
            let isPrivate = followerProfile.privacy_settings?.is_private_account ?? false
            
            try await RelationshipService.shared.follow(userId: followerId, isPrivate: isPrivate)
            
            await MainActor.run {
                self.followBackStatus = isPrivate ? .pending : .following
                self.isFollowingBack = false
            }
        } catch {
            await MainActor.run {
                self.isFollowingBack = false
            }
            print("Failed to follow back: \(error)")
        }
    }

    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    /// Determines if a follow notification is for a private account that requires accept/reject
    private func isFollowRequestForPrivateAccount(_ groupedNotification: GroupedNotification) -> Bool {
        // Check if any notification in the group has the "New Follow Request" title
        // This indicates it's for a private account that requires approval
        return groupedNotification.notifications.contains { notification in
            notification.title == "New Follow Request"
        }
    }
    
    // MARK: - Handle Follow Request Actions
    private func handleFollowRequestAction(
        groupedNotification: GroupedNotification, 
        action: FollowRequestAction,
        authViewModel: AuthViewModel,
        notificationService: NotificationService
    ) async {
        guard let latestNotification = groupedNotification.latestNotification,
              let followerId = latestNotification.data?.followerId else {
            return
        }
        
        do {
            switch action {
            case .accept:
                try await RelationshipService.shared.acceptFollowRequest(from: followerId)
                
                // Send notification to the follower that their request was accepted
                let currentUserProfile = try await SupabaseService.shared.client
                    .from("profiles")
                    .select()
                    .eq("id", value: authViewModel.user?.id ?? "")
                    .single()
                    .execute()
                    .value
                
                if let profile = currentUserProfile as? Profile {
                    let data = NotificationData(
                        followerId: UUID(uuidString: authViewModel.user?.id ?? "") ?? UUID(),
                        followerName: profile.displayName ?? profile.username ?? "Someone",
                        followerAvatarUrl: profile.avatar_url
                    )
                    
                    try await NotificationService.shared.createNotification(
                        userId: followerId,
                        type: .follow,
                        title: "Follow Request Accepted",
                        message: "\(profile.displayName ?? profile.username ?? "Someone") accepted your follow request!",
                        data: data
                    )
                }
                
            case .reject:
                try await RelationshipService.shared.declineFollowRequest(from: followerId)
            }
            
            // Remove the notification from the list
            await notificationService.deleteGroup(groupedNotification.key)
            
            // Refresh notifications to update the UI
            await notificationService.fetchNotifications()
            
            // Notify that follower counts should be refreshed
            NotificationCenter.default.post(name: NSNotification.Name("followerCountsChanged"), object: nil)
            
        } catch {
            // Error handling - could show an alert here
        }
    }
}

// MARK: - Enhanced Avatar Stack
struct EnhancedAvatarStack: View {
    let groupedNotification: GroupedNotification
    @EnvironmentObject var deepLinkService: DeepLinkService
    @Environment(\.presentationMode) private var presentationMode
    @State private var fetchedAvatarUrls: [String] = []
    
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
        
        return urls
    }
    
    private var userIds: [UUID] {
        let notifications = groupedNotification.notifications.sorted { $0.createdAt > $1.createdAt }
        let ids: [UUID?]
        switch groupedNotification.type {
        case .like:
            ids = notifications.map { $0.data?.likerId }
        case .comment:
            ids = notifications.map { $0.data?.commenterId }
        case .follow:
            ids = notifications.map { $0.data?.followerId }
        case .repost:
            ids = notifications.map { $0.data?.reposterId }
        default:
            ids = [nil]
        }
        
        return ids.compactMap { $0 }
    }
    
    private var uniqueAvatarUrls: [String] {
        // First try to use the avatar URLs from notification data
        var seen = Set<String>()
        var validUrls: [String] = []
        
        for url in avatarUrls {
            guard let url = url, !url.isEmpty else { continue }
            if !seen.contains(url) {
                seen.insert(url)
                validUrls.append(url)
            }
        }
        
        // If we don't have enough valid URLs, use the fetched ones
        if validUrls.isEmpty && !fetchedAvatarUrls.isEmpty {
            seen.removeAll()
            for url in fetchedAvatarUrls {
                if !seen.contains(url) {
                    seen.insert(url)
                    validUrls.append(url)
                }
            }
        }
        
        return validUrls
    }

    var body: some View {
        ZStack {
            if uniqueAvatarUrls.count == 1 {
                // Single avatar
                ProfileAvatar(
                    avatarUrl: uniqueAvatarUrls[0], 
                    size: 44,
                    borderWidth: 1,
                    borderColor: Color(.systemGray5)
                )
            } else if uniqueAvatarUrls.count == 2 {
                // Two overlapping avatars - cleaner positioning
                ProfileAvatar(
                    avatarUrl: uniqueAvatarUrls[1], 
                    size: 30,
                    borderWidth: 2,
                    borderColor: Color(.systemBackground)
                )
                .offset(x: 7, y: 7)
                
                ProfileAvatar(
                    avatarUrl: uniqueAvatarUrls[0], 
                    size: 30,
                    borderWidth: 2,
                    borderColor: Color(.systemBackground)
                )
                .offset(x: -7, y: -7)
            } else if uniqueAvatarUrls.count >= 3 {
                // Three overlapping avatars - improved positioning
                ProfileAvatar(
                    avatarUrl: uniqueAvatarUrls[2], 
                    size: 26,
                    borderWidth: 2,
                    borderColor: Color(.systemBackground)
                )
                .offset(x: 9, y: 9)
                
                ProfileAvatar(
                    avatarUrl: uniqueAvatarUrls[1], 
                    size: 26,
                    borderWidth: 2,
                    borderColor: Color(.systemBackground)
                )
                .offset(x: -9, y: 0)
                
                ProfileAvatar(
                    avatarUrl: uniqueAvatarUrls[0], 
                    size: 26,
                    borderWidth: 2,
                    borderColor: Color(.systemBackground)
                )
                .offset(x: 0, y: -9)
            } else {
                // Fallback for no valid avatars - use ProfileAvatar for consistency
                ProfileAvatar(
                    avatarUrl: nil, 
                    size: 44,
                    borderWidth: 1,
                    borderColor: Color(.systemGray5)
                )
            }
        }
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .onTapGesture {
            // Navigate to the first user profile represented in this avatar stack.
            if let firstUserId = userIds.first {
                // Don't dismiss the notifications view - let it stay open
                print("🔗 [EnhancedAvatarStack] Navigating to profile: \(firstUserId)")
                // Navigate immediately without dismissing the NotificationView
                deepLinkService.activeProfileID = firstUserId
                deepLinkService.shouldNavigate = true
            }
        }
        .onAppear {
            // Fetch avatar URLs if they're missing from notification data
            if uniqueAvatarUrls.isEmpty && !userIds.isEmpty {
                Task {
                    await fetchMissingAvatarUrls()
                }
            }
        }
    }
    
    private func fetchMissingAvatarUrls() async {
        guard !userIds.isEmpty else { return }
        
        do {
            let client = SupabaseService.shared.client
            let profiles: [Profile] = try await client
                .from("profiles")
                .select("id, avatar_url")
                .in("id", values: userIds.map { $0.uuidString })
                .execute()
                .value
            
            await MainActor.run {
                self.fetchedAvatarUrls = profiles.compactMap { profile in
                    guard let avatarUrl = profile.avatar_url, !avatarUrl.isEmpty else { return nil }
                    return avatarUrl
                }
            }
        } catch {
            print("❌ [EnhancedAvatarStack] Failed to fetch avatar URLs: \(error)")
        }
    }
}

// MARK: - Legacy Components (keeping for compatibility)
struct GroupedNotificationRowView: View {
    let groupedNotification: GroupedNotification
    let onTap: () -> Void
    let onDelete: () -> Void
    let authViewModel: AuthViewModel
    let notificationService: NotificationService
    
    var body: some View {
        EnhancedGroupedNotificationRowView(
            groupedNotification: groupedNotification,
            onTap: onTap,
            onDelete: onDelete,
            authViewModel: authViewModel,
            notificationService: notificationService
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

// MARK: - Test Functions
extension NotificationView {
    private func testSocialNotification() async {
        guard let currentUser = authViewModel.user else {
            print("❌ [NotificationView] No current user for testing")
            return
        }
        
        print("🔔 [NotificationView] Testing social notification...")
        
        // Convert string ID to UUID for testing
        let testUserId = UUID(uuidString: currentUser.id) ?? UUID()
        
        // Create a test notification with proper data structure
        let testData = NotificationData(
            reviewId: "test-review-123",
            commentId: UUID(),
            likerId: testUserId,
            likerName: "Test User",
            commenterId: testUserId,
            commenterName: "Test User",
            reviewTitle: "Test Review",
            reviewType: "song",
            commentContent: "This is a test comment",
            followerId: testUserId,
            followerName: "Test User",
            contentId: UUID(),
            contentType: "review",
            contentTitle: "Test Content"
        )
        
        // Test like notification
        await SocialNotificationService.shared.sendLikeNotification(
            to: currentUser.id,
            from: "Test User",
            likerId: currentUser.id,
            contentType: "review",
            contentId: "test-review-123"
        )
        
        print("✅ [NotificationView] Test notification sent!")
        print("🔗 [NotificationView] Test notification data: \(testData.description)")
    }
}

// MARK: - Preview
struct NotificationView_Previews: PreviewProvider {
    static var previews: some View {
        NotificationView()
            .environmentObject(DeepLinkService.shared)
    }
} 
