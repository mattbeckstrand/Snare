import SwiftUI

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