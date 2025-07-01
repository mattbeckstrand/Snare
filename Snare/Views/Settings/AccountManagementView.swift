import SwiftUI

// MARK: - Account Management
struct AccountManagementView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        List {
            Section("Email & Password") {
                // Email row (read-only for now)
                HStack {
                    Text("Email")
                    Spacer()
                    Text(AuthService.shared.session?.user.email ?? "Unknown")
                        .foregroundColor(.secondary)
                }
                
                // Navigate to change password
                NavigationLink(destination: ChangePasswordView()) {
                    HStack {
                        Text("Password")
                        Spacer()
                        Text("Change")
                            .foregroundColor(.secondary)
                    }
                }
            }
            
            // Additional account-related actions can go here in the future
            /* Example template
            Section("Account Activity") {
                NavigationLink(destination: LoginActivityView()) {
                    Text("Login Activity")
                }
            }
            */
        }
        .navigationTitle("Account Management")
        .navigationBarTitleDisplayMode(.large)
    }
} 