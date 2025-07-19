import SwiftUI

// MARK: - Listening History Settings
struct ListeningHistorySettingsView: View {
    @AppStorage("enableListeningHistory") private var enableHistory = true
    @AppStorage("shareListeningWithFriends") private var shareWithFriends = true
    @AppStorage("includeSkippedSongs") private var includeSkipped = false
    
    var body: some View {
        List {
            Section("History Tracking") {
                Toggle("Enable Listening History", isOn: $enableHistory)
                Toggle("Share with Friends", isOn: $shareWithFriends)
                Toggle("Include Skipped Songs", isOn: $includeSkipped)
            }
            
            /*
            // Data Management – currently disabled until backend hooks are ready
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
            */
        }
        .navigationTitle("Listening History")
        .navigationBarTitleDisplayMode(.large)
    }
} 