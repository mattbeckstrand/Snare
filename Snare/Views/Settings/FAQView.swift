import SwiftUI

struct FAQView: View {
    private let faqs: [(question: String, answer: String)] = [
        ("How do I create an account?", "Tap the Sign Up button on the login screen and follow the prompts."),
        ("How do I reset my password?", "On the login screen, tap ‘Forgot Password?’ and enter your email address. We’ll send you instructions to reset it."),
        ("How do I review a song or album?", "Find the song or album, tap the review icon, add your rating and comment, then tap Submit."),
        ("Can I connect my streaming accounts?", "Yes. Go to Settings → Music Platforms to connect Spotify or Apple Music."),
        ("How do I delete my account?", "Navigate to Settings → Account Management → Delete Account and follow the confirmation prompts."),
    ]
    var body: some View {
        List {
            ForEach(faqs, id: \.question) { item in
                DisclosureGroup(item.question) {
                    Text(item.answer)
                        .padding(.vertical, 4)
                }
            }
        }
        .navigationTitle("FAQ")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack { FAQView() }
} 