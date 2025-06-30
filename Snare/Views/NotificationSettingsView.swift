import SwiftUI

struct NotificationSettingsView: View {
    @State private var pushNotificationsEnabled = true
    @State private var newFollowersEnabled = true
    @State private var newMessagesEnabled = true
    @State private var musicRecommendationsEnabled = false
    @State private var weeklyRecapEnabled = true
    @State private var friendActivityEnabled = true
    @State private var emailNotificationsEnabled = false
    @State private var marketingEmailsEnabled = false
    
    var body: some View {
        List {
            // Push Notifications Section
            Section {
                Toggle("Push Notifications", isOn: $pushNotificationsEnabled)
                
                if pushNotificationsEnabled {
                    Group {
                        Toggle("New Followers", isOn: $newFollowersEnabled)
                        Toggle("New Messages", isOn: $newMessagesEnabled)
                        Toggle("Friend Activity", isOn: $friendActivityEnabled)
                        Toggle("Music Recommendations", isOn: $musicRecommendationsEnabled)
                        Toggle("Weekly Recap", isOn: $weeklyRecapEnabled)
                    }
                    .disabled(!pushNotificationsEnabled)
                }
            } header: {
                Text("Push Notifications")
            } footer: {
                if !pushNotificationsEnabled {
                    Text("Push notifications are disabled. You can enable them in your device settings.")
                } else {
                    Text("Choose which activities you'd like to be notified about.")
                }
            }
            
            // Email Notifications Section
            Section {
                Toggle("Email Notifications", isOn: $emailNotificationsEnabled)
                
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
                        Toggle("New Feature Updates", isOn: $marketingEmailsEnabled)
                    }
                }
                
                Toggle("Marketing Emails", isOn: $marketingEmailsEnabled)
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
            } header: {
                Text("Management")
            }
        }
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.large)
    }
    
    private func getCurrentUserEmail() -> String {
        // TODO: Get actual user email
        return "user@example.com"
    }
    
    private func resetToDefaults() {
        pushNotificationsEnabled = true
        newFollowersEnabled = true
        newMessagesEnabled = true
        musicRecommendationsEnabled = false
        weeklyRecapEnabled = true
        friendActivityEnabled = true
        emailNotificationsEnabled = false
        marketingEmailsEnabled = false
    }
}

#Preview {
    NavigationView {
        NotificationSettingsView()
    }
} 