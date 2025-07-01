import SwiftUI

struct AboutView: View {
    var body: some View {
        List {
            Section("Application Info") {
                HStack {
                    Text("Version")
                    Spacer()
                    Text("1.0.0 (Build 1)")
                        .foregroundColor(.secondary)
                }
            }
            
            Section("Legal") {
                Text("Terms of Service")
                Text("Privacy Policy")
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.large)
    }
}

#Preview {
    NavigationView {
        AboutView()
    }
} 