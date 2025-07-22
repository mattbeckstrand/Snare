import SwiftUI

struct NotificationSettingsView: View {
    @EnvironmentObject var profileViewModel: ProfileViewModel
    @State private var isLoading = false
    @State private var showingAlert = false
    @State private var alertMessage = ""
    
    // Notification Settings State - initialized from user profile
    @State private var pushNotificationsEnabled = true
    @State private var newFollowersEnabled = true
    @State private var newMessagesEnabled = true
    @State private var musicRecommendationsEnabled = false
    @State private var weeklyRecapEnabled = true
    @State private var friendActivityEnabled = true
    @State private var emailNotificationsEnabled = false
    @State private var marketingEmailsEnabled = false
    @State private var likesEnabled = true
    @State private var commentsEnabled = true
    @State private var listeningActivityEnabled = true
    
    // Track initial load to prevent saving on first appearance
    @State private var hasLoaded = false
    
    var body: some View {
        List {
            // Push Notifications Section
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
                
                if pushNotificationsEnabled {
                    Group {
                        Toggle("New Followers", isOn: $newFollowersEnabled)
                            .onChange(of: newFollowersEnabled) { newValue in
                                if hasLoaded {
                                    saveNotificationSettings()
                                }
                            }
                        
                        Toggle("New Messages", isOn: $newMessagesEnabled)
                            .onChange(of: newMessagesEnabled) { newValue in
                                if hasLoaded {
                                    saveNotificationSettings()
                                }
                            }
                        
                        Toggle("Friend Activity", isOn: $friendActivityEnabled)
                            .onChange(of: friendActivityEnabled) { newValue in
                                if hasLoaded {
                                    saveNotificationSettings()
                                }
                            }
                        
                        Toggle("Music Recommendations", isOn: $musicRecommendationsEnabled)
                            .onChange(of: musicRecommendationsEnabled) { newValue in
                                if hasLoaded {
                                    saveNotificationSettings()
                                }
                            }
                        
                        Toggle("Weekly Recap", isOn: $weeklyRecapEnabled)
                            .onChange(of: weeklyRecapEnabled) { newValue in
                                if hasLoaded {
                                    saveNotificationSettings()
                                }
                            }
                    }
                }
            } header: {
                Text("Push Notifications")
            } footer: {
                if !pushNotificationsEnabled {
                    Text("Push notifications are disabled. You can enable them in your device settings.")
                } else if PushNotificationService.shared.authorizationStatus == .denied {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Notifications are currently denied.")
                        Button("Open Settings") {
                            PushNotificationService.shared.openNotificationSettings()
                        }
                        .foregroundColor(.blue)
                    }
                } else if PushNotificationService.shared.authorizationStatus == .notDetermined {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Notifications not yet requested.")
                        Button("Request Permissions") {
                            Task {
                                await PushNotificationService.shared.requestAuthorization()
                            }
                        }
                        .foregroundColor(.blue)
                    }
                } else if PushNotificationService.shared.authorizationStatus == .provisional {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Provisional notifications enabled. For full functionality, request full permissions.")
                        Button("Request Full Permissions") {
                            Task {
                                await PushNotificationService.shared.requestFullAuthorization()
                            }
                        }
                        .foregroundColor(.blue)
                    }
                } else {
                    Text("Choose which activities you'd like to be notified about.")
                }
            }
            
            // Core Notifications (from database model)
            Section {
                Toggle("Likes", isOn: $likesEnabled)
                    .onChange(of: likesEnabled) { newValue in
                        if hasLoaded {
                            saveNotificationSettings()
                        }
                    }
                
                Toggle("Comments", isOn: $commentsEnabled)
                    .onChange(of: commentsEnabled) { newValue in
                        if hasLoaded {
                            saveNotificationSettings()
                        }
                    }
                
                Toggle("Listening Activity", isOn: $listeningActivityEnabled)
                    .onChange(of: listeningActivityEnabled) { newValue in
                        if hasLoaded {
                            saveNotificationSettings()
                        }
                    }
            } header: {
                Text("Activity Notifications")
            } footer: {
                Text("Core notifications for interactions with your content and activity.")
            }
            
            // Email Notifications Section
            Section {
                Toggle("Email Notifications", isOn: $emailNotificationsEnabled)
                    .onChange(of: emailNotificationsEnabled) { newValue in
                        if hasLoaded {
                            saveNotificationSettings()
                        }
                    }
                
                if emailNotificationsEnabled {
                    Group {
                        HStack {
                            Text("Notification Frequency")
                            Spacer()
                            Text("Weekly")
                                .foregroundColor(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            // TODO: Navigate to frequency settings
                        }
                        
                        Toggle("Weekly Music Summary", isOn: $weeklyRecapEnabled)
                            .onChange(of: weeklyRecapEnabled) { newValue in
                                if hasLoaded {
                                    saveNotificationSettings()
                                }
                            }
                        
                        Toggle("New Feature Updates", isOn: $marketingEmailsEnabled)
                            .onChange(of: marketingEmailsEnabled) { newValue in
                                if hasLoaded {
                                    saveNotificationSettings()
                                }
                            }
                    }
                }
                
                Toggle("Marketing Emails", isOn: $marketingEmailsEnabled)
                    .onChange(of: marketingEmailsEnabled) { newValue in
                        if hasLoaded {
                            saveNotificationSettings()
                        }
                    }
            } header: {
                Text("Email Notifications")
            } footer: {
                Text("We'll send notifications to \(getCurrentUserEmail())")
            }
            
            // Quiet Hours Section
            Section {
                HStack {
                    Text("Quiet Hours")
                    Spacer()
                    Text("10:00 PM - 8:00 AM")
                        .foregroundColor(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    // TODO: Navigate to quiet hours settings
                }
                
                Toggle("Pause Notifications During Quiet Hours", isOn: .constant(true))
            } header: {
                Text("Quiet Hours")
            } footer: {
                Text("Notifications will be paused during your quiet hours, except for direct messages.")
            }
            
            // Sound & Badges Section
            Section {
                HStack {
                    Text("Notification Sound")
                    Spacer()
                    Text("Default")
                        .foregroundColor(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    // TODO: Navigate to sound settings
                }
                
                Toggle("Show Badge Count", isOn: .constant(true))
                Toggle("Show Previews", isOn: .constant(true))
            } header: {
                Text("Sound & Badges")
            }
            
            // Management Section
            Section {
                Button("Clear All Notifications") {
                    // TODO: Clear all notifications
                }
                .foregroundColor(.blue)
                
                Button("Reset to Defaults") {
                    resetToDefaults()
                }
                .foregroundColor(.blue)
                
                #if DEBUG
                Button("Send Test Notification") {
                    PushNotificationService.shared.sendTestNotification()
                }
                .foregroundColor(.orange)
                
                Button("Check Notification Settings") {
                    Task {
                        let settings = await PushNotificationService.shared.getDetailedNotificationSettings()
                        print("🔔 [NotificationSettingsView] Detailed settings:\n\(settings)")
                    }
                }
                .foregroundColor(.purple)
                
                NavigationLink(destination: PushNotificationTestView()) {
                    HStack {
                        Image(systemName: "testtube.2")
                            .foregroundColor(.green)
                        Text("Comprehensive Testing")
                            .foregroundColor(.green)
                    }
                }
                #endif
            } header: {
                Text("Management")
            }
        }
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.large)
        .onAppear {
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
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.1))
                }
            }
        )
    }
    
    private func loadNotificationSettings() {
        guard let user = profileViewModel.user,
              let notificationSettings = user.notification_settings else {
            // Set default values if no notification settings exist
            setDefaultNotificationSettings()
            hasLoaded = true
            return
        }
        
        // Load existing settings
        likesEnabled = notificationSettings.likes ?? true
        commentsEnabled = notificationSettings.comments ?? true
        newMessagesEnabled = notificationSettings.messages ?? true
        listeningActivityEnabled = notificationSettings.listening_activity ?? true
        
        // Set other UI-specific defaults
        pushNotificationsEnabled = true
        newFollowersEnabled = true
        musicRecommendationsEnabled = false
        weeklyRecapEnabled = true
        friendActivityEnabled = true
        emailNotificationsEnabled = false
        marketingEmailsEnabled = false
        
        hasLoaded = true
    }
    
    private func setDefaultNotificationSettings() {
        pushNotificationsEnabled = true
        newFollowersEnabled = true
        newMessagesEnabled = true
        musicRecommendationsEnabled = false
        weeklyRecapEnabled = true
        friendActivityEnabled = true
        emailNotificationsEnabled = false
        marketingEmailsEnabled = false
        likesEnabled = true
        commentsEnabled = true
        listeningActivityEnabled = true
    }
    
    private func saveNotificationSettings() {
        isLoading = true
        
        let notificationSettings = NotificationSettings(
            likes: likesEnabled,
            comments: commentsEnabled,
            messages: newMessagesEnabled,
            listening_activity: listeningActivityEnabled
        )
        
        Task {
            await profileViewModel.updateNotificationSettings(notificationSettings)
            
            await MainActor.run {
                isLoading = false
                
                if profileViewModel.error != nil {
                    alertMessage = "Failed to update notification settings. Please try again."
                    showingAlert = true
                } else {
                    // Optional: Show success message
                    // alertMessage = "Notification settings updated successfully."
                    // showingAlert = true
                }
            }
        }
    }
    
    private func getCurrentUserEmail() -> String {
        return profileViewModel.user?.name ?? "user@example.com"
    }
    
    private func resetToDefaults() {
        setDefaultNotificationSettings()
        if hasLoaded {
            saveNotificationSettings()
        }
    }
}

#Preview {
    NavigationView {
        NotificationSettingsView()
            .environmentObject(ProfileViewModel.shared)
    }
} 