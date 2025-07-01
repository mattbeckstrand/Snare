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