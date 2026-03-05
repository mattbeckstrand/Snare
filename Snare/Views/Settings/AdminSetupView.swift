import SwiftUI

struct AdminSetupView: View {
    @StateObject private var adminService = AdminService.shared
    @State private var userId = ""
    @State private var showingAlert = false
    @State private var alertMessage = ""
    @State private var isSuccess = false
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("Admin Setup")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                
                Text("Make a user an admin by entering their user ID")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("User ID")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    TextField("Enter user ID", text: $userId)
                        .textFieldStyle(.roundedBorder)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                
                Button("Make Admin") {
                    makeUserAdmin()
                }
                .buttonStyle(.borderedProminent)
                .disabled(userId.isEmpty || adminService.isLoading)
                
                if adminService.isLoading {
                    ProgressView("Processing...")
                }
                
                Spacer()
            }
            .padding()
            .navigationTitle("Admin Setup")
            .navigationBarTitleDisplayMode(.inline)
            .alert(isSuccess ? "Success" : "Error", isPresented: $showingAlert) {
                Button("OK") { }
            } message: {
                Text(alertMessage)
            }
        }
    }
    
    private func makeUserAdmin() {
        guard !userId.isEmpty else { return }
        
        Task {
            do {
                try await adminService.makeUserAdmin(userId: userId)
                await MainActor.run {
                    alertMessage = "User \(userId) is now an admin!"
                    isSuccess = true
                    showingAlert = true
                    userId = ""
                }
            } catch {
                await MainActor.run {
                    alertMessage = "Failed to make user admin: \(error.localizedDescription)"
                    isSuccess = false
                    showingAlert = true
                }
            }
        }
    }
}

#Preview {
    AdminSetupView()
} 