import SwiftUI

struct NotificationSettingsView: View {
    @EnvironmentObject var profileViewModel: ProfileViewModel
    @State private var isLoading = false
    @State private var showingAlert = false
    @State private var alertMessage = ""
    @State private var isTesting = false
    
    // Only include settings that are actually implemented in the database
    @State private var pushNotificationsEnabled = true
    @State private var likesEnabled = true
    @State private var commentsEnabled = true
    @State private var messagesEnabled = true
    @State private var listeningActivityEnabled = true
    @State private var followsEnabled = true
    @State private var repostsEnabled = true
    
    // Track initial load to prevent saving on first appearance
    @State private var hasLoaded = false
    
    var body: some View {
        List {
            // System Push Notifications Section
            Section {
                HStack {
                    Toggle("Push Notifications", isOn: $pushNotificationsEnabled)
                        .onChange(of: pushNotificationsEnabled) { newValue in
                            if hasLoaded {
                                saveNotificationSettings()
                            }
                        }
                    
                    Spacer()
                    
                    Text(PushNotificationService.shared.getNotificationStatusDescription())
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                if !pushNotificationsEnabled {
                    Text("All notifications are disabled")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else if PushNotificationService.shared.authorizationStatus == .denied {
                    Button("Open Settings") {
                        PushNotificationService.shared.openNotificationSettings()
                    }
                    .foregroundColor(.blue)
                } else if PushNotificationService.shared.authorizationStatus == .notDetermined {
                    Button("Request Permissions") {
                        Task {
                            await PushNotificationService.shared.requestAuthorization()
                        }
                    }
                    .foregroundColor(.blue)
                } else if PushNotificationService.shared.authorizationStatus == .provisional {
                    Button("Request Full Permissions") {
                        Task {
                            await PushNotificationService.shared.requestFullAuthorization()
                        }
                    }
                    .foregroundColor(.blue)
                }
            } header: {
                Text("System Settings")
            } footer: {
                if !pushNotificationsEnabled {
                    Text("Push notifications are turned off. No notifications will be received.")
                } else if PushNotificationService.shared.authorizationStatus == .denied {
                    Text("Notifications are currently denied. Tap 'Open Settings' to enable them.")
                } else if PushNotificationService.shared.authorizationStatus == .notDetermined {
                    Text("Notifications not yet requested. Tap 'Request Permissions' to enable them.")
                } else if PushNotificationService.shared.authorizationStatus == .provisional {
                    Text("Provisional notifications enabled. For full functionality, request full permissions.")
                } else {
                    Text("Push notifications are enabled for this app.")
                }
            }
            
            // Core Notifications (from database model - these actually work)
            Section {
                Toggle("Likes", isOn: $likesEnabled)
                    .onChange(of: likesEnabled) { newValue in
                        if hasLoaded {
                            saveNotificationSettings()
                        }
                    }
                    .disabled(!pushNotificationsEnabled)
                
                Toggle("Comments", isOn: $commentsEnabled)
                    .onChange(of: commentsEnabled) { newValue in
                        if hasLoaded {
                            saveNotificationSettings()
                        }
                    }
                    .disabled(!pushNotificationsEnabled)
                
                Toggle("Messages", isOn: $messagesEnabled)
                    .onChange(of: messagesEnabled) { newValue in
                        if hasLoaded {
                            saveNotificationSettings()
                        }
                    }
                    .disabled(!pushNotificationsEnabled)
                
                Toggle("Listening Activity", isOn: $listeningActivityEnabled)
                    .onChange(of: listeningActivityEnabled) { newValue in
                        if hasLoaded {
                            saveNotificationSettings()
                        }
                    }
                    .disabled(!pushNotificationsEnabled)
                
                Toggle("Follows", isOn: $followsEnabled)
                    .onChange(of: followsEnabled) { newValue in
                        if hasLoaded {
                            saveNotificationSettings()
                        }
                    }
                    .disabled(!pushNotificationsEnabled)
                
                Toggle("Reposts", isOn: $repostsEnabled)
                    .onChange(of: repostsEnabled) { newValue in
                        if hasLoaded {
                            saveNotificationSettings()
                        }
                    }
                    .disabled(!pushNotificationsEnabled)
            } header: {
                Text("Notification Types")
            } footer: {
                if !pushNotificationsEnabled {
                    Text("Enable push notifications above to configure notification types.")
                } else {
                    Text("Choose which activities you'd like to be notified about.")
                }
            }
            
            // Management Section
            Section {
                Button("Clear All Notifications") {
                    clearAllNotifications()
                }
                .foregroundColor(.blue)
                
                Button("🔄 Refresh Settings") {
                    Task {
                        // Clear cache and reload settings
                        CacheService.shared.remove(for: "profile_cache")
                        CacheService.shared.remove(for: "current_user_profile")
                        await profileViewModel.fetchUserProfile()
                        await MainActor.run {
                            loadNotificationSettings()
                        }
                    }
                }
                .foregroundColor(.blue)
                
                #if DEBUG
                Button("🧪 Test Local Notification") {
                    PushNotificationService.shared.sendTestNotification()
                }
                .foregroundColor(.orange)
                
                Button("🚀 Test Push Notification") {
                    testPushNotification()
                }
                .foregroundColor(.green)
                
                Button("🔔 Test Edge Function") {
                    testEdgeFunction()
                }
                .foregroundColor(.purple)
                
                Button("📱 Register Device Token") {
                    registerDeviceToken()
                }
                .foregroundColor(.blue)
                #endif
            } header: {
                Text("Management")
            }
            
            // Debug Section (only in DEBUG builds)
            #if DEBUG
            Section {
                NavigationLink(destination: PushNotificationTestView()) {
                    SettingsRow(
                        icon: "ladybug",
                        title: "Push Notification Debug",
                        subtitle: "Test device tokens and notifications",
                        hasDisclosure: true
                    )
                }
            } header: {
                Text("Debug Tools")
            } footer: {
                Text("Debug tools for testing push notifications and device token registration.")
            }
            #endif
        }
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.large)
        .onAppear {
            // Force refresh profile data to ensure we have the latest notification settings
            Task {
                // Clear the profile cache to ensure we get fresh data
                CacheService.shared.remove(for: "profile_cache")
                
                // Fetch fresh profile data
                await profileViewModel.fetchUserProfile()
                
                await MainActor.run {
                    loadNotificationSettings()
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .userProfileUpdated)) { _ in
            // Refresh settings when user profile is updated
            loadNotificationSettings()
        }
        .alert("Settings Update", isPresented: $showingAlert) {
            Button("OK") { }
        } message: {
            Text(alertMessage)
        }
        .disabled(isLoading)
        .overlay(
            Group {
                if isLoading || isTesting {
                    ProgressView(isLoading ? "Loading..." : "Testing...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.1))
                }
            }
        )
    }
    
    private func loadNotificationSettings() {
        print("🔄 [NotificationSettingsView] loadNotificationSettings() called")
        print("🔄 [NotificationSettingsView] ProfileViewModel.user exists: \(profileViewModel.user != nil)")
        
        guard let user = profileViewModel.user else {
            print("⚠️ [NotificationSettingsView] No user data available in ProfileViewModel")
            // Set default values if no user data exists
            setDefaultNotificationSettings()
            hasLoaded = true
            return
        }
        
        print("🔄 [NotificationSettingsView] User ID: \(user.id)")
        print("🔄 [NotificationSettingsView] User notification_settings exists: \(user.notification_settings != nil)")
        
        guard let notificationSettings = user.notification_settings else {
            print("⚠️ [NotificationSettingsView] No notification settings found for user, using defaults")
            // Set default values if no notification settings exist
            setDefaultNotificationSettings()
            hasLoaded = true
            return
        }
        
        print("✅ [NotificationSettingsView] Loading notification settings from ProfileViewModel")
        print("📱 Push notifications: \(notificationSettings.push_notifications_enabled ?? true)")
        print("❤️ Likes: \(notificationSettings.likes ?? true)")
        print("💬 Comments: \(notificationSettings.comments ?? true)")
        print("💌 Messages: \(notificationSettings.messages ?? true)")
        print("🎵 Listening activity: \(notificationSettings.listening_activity ?? true)")
        print("👥 Follows: \(notificationSettings.follows ?? true)")
        print("🔄 Reposts: \(notificationSettings.reposts ?? true)")
        
        // Load existing settings from database
        pushNotificationsEnabled = notificationSettings.push_notifications_enabled ?? true
        likesEnabled = notificationSettings.likes ?? true
        commentsEnabled = notificationSettings.comments ?? true
        messagesEnabled = notificationSettings.messages ?? true
        listeningActivityEnabled = notificationSettings.listening_activity ?? true
        followsEnabled = notificationSettings.follows ?? true
        repostsEnabled = notificationSettings.reposts ?? true
        
        print("✅ [NotificationSettingsView] Settings loaded into local state")
        hasLoaded = true
    }
    
    private func setDefaultNotificationSettings() {
        pushNotificationsEnabled = true
        likesEnabled = true
        commentsEnabled = true
        messagesEnabled = true
        listeningActivityEnabled = true
        followsEnabled = true
        repostsEnabled = true
    }
    
    private func saveNotificationSettings() {
        print("💾 [NotificationSettingsView] saveNotificationSettings() called")
        isLoading = true
        
        print("💾 [NotificationSettingsView] Saving notification settings...")
        print("📱 Push notifications: \(pushNotificationsEnabled)")
        print("❤️ Likes: \(likesEnabled)")
        print("💬 Comments: \(commentsEnabled)")
        print("💌 Messages: \(messagesEnabled)")
        print("🎵 Listening activity: \(listeningActivityEnabled)")
        print("👥 Follows: \(followsEnabled)")
        print("🔄 Reposts: \(repostsEnabled)")
        
        let notificationSettings = NotificationSettings(
            push_notifications_enabled: pushNotificationsEnabled,
            likes: likesEnabled,
            comments: commentsEnabled,
            messages: messagesEnabled,
            listening_activity: listeningActivityEnabled,
            follows: followsEnabled,
            reposts: repostsEnabled
        )
        
        print("💾 [NotificationSettingsView] Created NotificationSettings object")
        
        Task {
            print("💾 [NotificationSettingsView] Calling ProfileViewModel.updateNotificationSettings...")
            await profileViewModel.updateNotificationSettings(notificationSettings)
            
            await MainActor.run {
                isLoading = false
                
                if profileViewModel.error != nil {
                    print("❌ [NotificationSettingsView] Failed to save notification settings: \(profileViewModel.error ?? "Unknown error")")
                    alertMessage = "Failed to update notification settings. Please try again."
                    showingAlert = true
                } else {
                    print("✅ [NotificationSettingsView] Notification settings saved successfully")
                    
                    // Clear profile cache to ensure fresh data on next load
                    CacheService.shared.remove(for: "profile_cache")
                    CacheService.shared.remove(for: "current_user_profile")
                    
                    print("🗑️ [NotificationSettingsView] Profile cache cleared")
                    
                    // Optionally show success message
                    // alertMessage = "Notification settings updated successfully!"
                    // showingAlert = true
                }
            }
        }
    }
    
    private func clearAllNotifications() {
        Task {
            await NotificationService.shared.markAllAsRead()
            PushNotificationService.shared.clearBadge()
        }
    }
    
    #if DEBUG
    private func testPushNotification() {
        Task {
            do {
                let session = try await SupabaseService.shared.client.auth.session
                let userId = session.user.id.uuidString
                
                try await SupabaseService.shared.sendPushNotification(
                    userId: userId,
                    title: "🧪 Test Push Notification",
                    body: "This is a test push notification from the app!",
                    type: "test",
                    data: ["source": "swift_test", "timestamp": Date().timeIntervalSince1970],
                    badge: 1
                )
                
                await MainActor.run {
                    alertMessage = "✅ Push notification sent successfully!"
                    showingAlert = true
                }
            } catch {
                await MainActor.run {
                    alertMessage = "❌ Failed to send push notification: \(error.localizedDescription)"
                    showingAlert = true
                }
            }
        }
    }
    
    private func testEdgeFunction() {
        Task {
            await MainActor.run { isTesting = true }
            
            do {
                await PushNotificationService.shared.testEdgeFunction()
                
                await MainActor.run {
                    alertMessage = "✅ Edge function test completed! Check console logs for details."
                    showingAlert = true
                    isTesting = false
                }
            } catch {
                await MainActor.run {
                    alertMessage = "❌ Edge function test failed: \(error.localizedDescription)"
                    showingAlert = true
                    isTesting = false
                }
            }
        }
    }
    
    private func registerDeviceToken() {
        Task {
            await MainActor.run { isTesting = true }
            
            do {
                let granted = await PushNotificationService.shared.requestAuthorization()
                
                await MainActor.run {
                    if granted {
                        alertMessage = "✅ Device token registration triggered! Check console logs for token details."
                    } else {
                        alertMessage = "❌ Failed to get notification permissions"
                    }
                    showingAlert = true
                    isTesting = false
                }
            } catch {
                await MainActor.run {
                    alertMessage = "❌ Device token registration failed: \(error.localizedDescription)"
                    showingAlert = true
                    isTesting = false
                }
            }
        }
    }
    #endif
}

#Preview {
    NavigationView {
        NotificationSettingsView()
            .environmentObject(ProfileViewModel.shared)
    }
}