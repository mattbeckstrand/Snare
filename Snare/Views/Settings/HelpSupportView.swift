import SwiftUI

// MARK: - Help & Support
struct HelpSupportView: View {
    // Replace YOUR_APP_ID with actual App Store ID
    private let appStoreID = "1234567890"

    var body: some View {
        List {
            // MARK: Get Help Section
            Section("Get Help") {
                NavigationLink(destination: FAQView()) {
                    Label("FAQ", systemImage: "questionmark.circle")
                }

                NavigationLink(destination: SupportMessageView(subject: "General Support", placeholder: "Describe your issue here...")) {
                    Label("Contact Support", systemImage: "envelope")
                }
            }

            // MARK: Feedback Section
            Section("Feedback") {
                Button {
                    rateApp()
                } label: {
                    Label("Rate the App", systemImage: "star")
                        .foregroundColor(.primary)
                }

                NavigationLink(destination: SupportMessageView(subject: "Bug Report", placeholder: "Describe the bug you encountered...")) {
                    Label("Report a Bug", systemImage: "exclamationmark.bubble")
                }

                NavigationLink(destination: SupportMessageView(subject: "Feature Suggestion", placeholder: "Describe the feature you'd like to see...")) {
                    Label("Suggest a Feature", systemImage: "lightbulb")
                }
            }
        }
        .navigationTitle("Help & Support")
        .navigationBarTitleDisplayMode(.large)
    }

    // MARK: - Helpers
    private func rateApp() {
        guard let url = URL(string: "itms-apps://itunes.apple.com/app/id\(appStoreID)?action=write-review") else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
} 