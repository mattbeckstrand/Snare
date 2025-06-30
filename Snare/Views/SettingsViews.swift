import SwiftUI

// MARK: - Account Management
struct AccountManagementView: View {
    var body: some View {
        List {
            Section("Email & Password") {
                HStack {
                    Text("Email")
                    Spacer()
                    Text("user@example.com")
                        .foregroundColor(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Text("Password")
                    Spacer()
                    Text("••••••••")
                        .foregroundColor(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            Section("Account Security") {
                HStack {
                    Text("Two-Factor Authentication")
                    Spacer()
                    Text("Off")
                        .foregroundColor(.red)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Text("Login Activity")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .navigationTitle("Account Management")
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - Listening History Settings
struct ListeningHistorySettingsView: View {
    @State private var enableHistory = true
    @State private var shareWithFriends = true
    @State private var includeSkipped = false
    
    var body: some View {
        List {
            Section("History Tracking") {
                Toggle("Enable Listening History", isOn: $enableHistory)
                Toggle("Share with Friends", isOn: $shareWithFriends)
                Toggle("Include Skipped Songs", isOn: $includeSkipped)
            }
            
            Section("Data Management") {
                HStack {
                    Text("Total Tracked")
                    Spacer()
                    Text("5,247 songs")
                        .foregroundColor(.secondary)
                }
                
                Button("Export History") {
                    // TODO: Export functionality
                }
                .foregroundColor(.blue)
                
                Button("Clear History") {
                    // TODO: Clear functionality
                }
                .foregroundColor(.red)
            }
        }
        .navigationTitle("Listening History")
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - Data Management
struct DataManagementView: View {
    var body: some View {
        List {
            Section("Storage Usage") {
                HStack {
                    Text("Cache")
                    Spacer()
                    Text("127 MB")
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Text("Downloaded Music")
                    Spacer()
                    Text("2.3 GB")
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Text("Profile Data")
                    Spacer()
                    Text("4.2 MB")
                        .foregroundColor(.secondary)
                }
            }
            
            Section("Actions") {
                Button("Clear Cache") {
                    // TODO: Clear cache
                }
                .foregroundColor(.blue)
                
                Button("Manage Downloads") {
                    // TODO: Manage downloads
                }
                .foregroundColor(.blue)
                
                Button("Export All Data") {
                    // TODO: Export data
                }
                .foregroundColor(.blue)
            }
        }
        .navigationTitle("Data Management")
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - Discovery Settings
struct DiscoverySettingsView: View {
    @State private var enableRecommendations = true
    @State private var basedOnListening = true
    @State private var basedOnFriends = true
    @State private var explicitContent = false
    
    var body: some View {
        List {
            Section("Recommendations") {
                Toggle("Enable Recommendations", isOn: $enableRecommendations)
                
                if enableRecommendations {
                    Toggle("Based on Listening History", isOn: $basedOnListening)
                    Toggle("Based on Friends", isOn: $basedOnFriends)
                    Toggle("Include Explicit Content", isOn: $explicitContent)
                }
            }
            
            Section("Social Discovery") {
                HStack {
                    Text("Discoverability")
                    Spacer()
                    Text("Everyone")
                        .foregroundColor(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Toggle("Show in Friend Suggestions", isOn: .constant(true))
            }
        }
        .navigationTitle("Discovery & Social")
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - Help & Support
struct HelpSupportView: View {
    var body: some View {
        List {
            Section("Get Help") {
                HStack {
                    Image(systemName: "questionmark.circle")
                        .foregroundColor(.blue)
                    Text("FAQ")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Image(systemName: "envelope")
                        .foregroundColor(.blue)
                    Text("Contact Support")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Image(systemName: "message")
                        .foregroundColor(.blue)
                    Text("Live Chat")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            Section("Feedback") {
                HStack {
                    Image(systemName: "star")
                        .foregroundColor(.blue)
                    Text("Rate the App")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Image(systemName: "exclamationmark.bubble")
                        .foregroundColor(.blue)
                    Text("Report a Bug")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Image(systemName: "lightbulb")
                        .foregroundColor(.blue)
                    Text("Suggest a Feature")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .navigationTitle("Help & Support")
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - About
struct AboutView: View {
    var body: some View {
        List {
            Section("App Information") {
                HStack {
                    Text("Version")
                    Spacer()
                    Text("1.0.0")
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Text("Build")
                    Spacer()
                    Text("100")
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Text("Developer")
                    Spacer()
                    Text("Snare Team")
                        .foregroundColor(.secondary)
                }
            }
            
            Section("Legal") {
                HStack {
                    Text("Terms of Service")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Text("Privacy Policy")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Text("Open Source Licenses")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            Section("Connect") {
                HStack {
                    Image(systemName: "globe")
                        .foregroundColor(.blue)
                    Text("Website")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Image(systemName: "envelope")
                        .foregroundColor(.blue)
                    Text("Email Us")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.large)
    }
} 