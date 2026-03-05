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
                NavigationLink("Terms of Service") {
                    TermsOfServiceView()
                }
                NavigationLink("Privacy Policy") {
                    PrivacyPolicyView()
                }
                NavigationLink("Community Guidelines") {
                    CommunityGuidelinesView()
                }
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.large)
    }
}

#Preview {
    NavigationStack {
        AboutView()
    }
} 