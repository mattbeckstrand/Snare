import SwiftUI

struct NotificationSettingsView: View {
    @EnvironmentObject var profileViewModel: ProfileViewModel
    @State private var isLoading = false
    @State private var showingAlert = false
    @State private var alertMessage = ""
    
    // Only include settings that are actually implemented in the database
    @State private var pushNotificationsEnabled = true
    @State private var likesEnabled = true
    @State private var commentsEnabled = true
    @State private var followsEnabled = true
    @State private var repostsEnabled = true
    @State private var mentionsEnabled = true
    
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
                
                Toggle("Mentions", isOn: $mentionsEnabled)
                    .onChange(of: mentionsEnabled) { newValue in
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
            } header: {
                Text("Management")
            } footer: {
                Text("Clear all notifications from your device.")
            }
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
                if isLoading {
                    ProgressView("Loading...")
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
        print("👥 Follows: \(notificationSettings.follows ?? true)")
        print("🔄 Reposts: \(notificationSettings.reposts ?? true)")
        print("📢 Mentions: \(notificationSettings.mentions ?? true)")
        
        // Load existing settings from database
        pushNotificationsEnabled = notificationSettings.push_notifications_enabled ?? true
        likesEnabled = notificationSettings.likes ?? true
        commentsEnabled = notificationSettings.comments ?? true
        followsEnabled = notificationSettings.follows ?? true
        repostsEnabled = notificationSettings.reposts ?? true
        mentionsEnabled = notificationSettings.mentions ?? true
        
        print("✅ [NotificationSettingsView] Settings loaded into local state")
        hasLoaded = true
    }
    
    private func setDefaultNotificationSettings() {
        pushNotificationsEnabled = true
        likesEnabled = true
        commentsEnabled = true
        followsEnabled = true
        repostsEnabled = true
        mentionsEnabled = true
    }
    
    private func saveNotificationSettings() {
        print("💾 [NotificationSettingsView] saveNotificationSettings() called")
        isLoading = true
        
        print("💾 [NotificationSettingsView] Saving notification settings...")
        print("📱 Push notifications: \(pushNotificationsEnabled)")
        print("❤️ Likes: \(likesEnabled)")
        print("💬 Comments: \(commentsEnabled)")
        print("👥 Follows: \(followsEnabled)")
        print("🔄 Reposts: \(repostsEnabled)")
        print("📢 Mentions: \(mentionsEnabled)")
        
        let notificationSettings = NotificationSettings(
            push_notifications_enabled: pushNotificationsEnabled,
            likes: likesEnabled,
            comments: commentsEnabled,
            follows: followsEnabled,
            reposts: repostsEnabled,
            mentions: mentionsEnabled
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
            await NotificationService.shared.clearAllNotifications()
            PushNotificationService.shared.clearBadge()
        }
    }
    

    

}

#Preview {
    NavigationView {
        NotificationSettingsView()
            .environmentObject(ProfileViewModel.shared)
    }
}