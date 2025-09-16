import SwiftUI

// MARK: - Discovery Settings
struct DiscoverySettingsView: View {
    @State private var enableRecommendations = true
    @State private var basedOnListening = true
    @State private var basedOnFriends = true
    @AppStorage("showExplicitContent") private var showExplicitContent = true
    
    var body: some View {
        List {
            Section("Recommendations") {
                Toggle("Enable Recommendations", isOn: $enableRecommendations)
                
                if enableRecommendations {
                    Toggle("Based on Listening History", isOn: $basedOnListening)
                    Toggle("Based on Friends", isOn: $basedOnFriends)
                    Toggle("Include Explicit Content", isOn: $showExplicitContent)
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