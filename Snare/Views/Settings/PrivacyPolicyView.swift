import SwiftUI

struct PrivacyPolicyView: View {
    private let content: String = """
    Privacy Policy
    ===============
    
    Last updated: July 17, 2025
    
    Snare ("we", "our", "us") is committed to protecting your privacy. This Privacy Policy explains how we collect, use, and share information when you use the Snare mobile application (the "App").
    
    1. Information We Collect
    -------------------------
    (a) Account Information – When you create an account, we collect your name, username, email address, and password.
    
    (b) Content – We collect the content you post, including reviews, comments, images, and audio snippets.
    
    (c) Usage Data – We collect information about your interactions with the App, such as the pages you view, the features you use, and the time spent on the App.
    
    (d) Device Information – We collect device identifiers, operating system, and crash logs to improve the App's performance.
    
    (e) Cookies & Similar Technologies – We may use cookies or similar technologies to collect usage and preference information.
    
    2. How We Use Information
    -------------------------
    • To provide and maintain the App.
    • To personalize your experience.
    • To communicate with you about updates or promotional offers.
    • To monitor and analyze trends and usage.
    • To detect, prevent, and address technical issues or harmful activity.
    
    3. How We Share Information
    ---------------------------
    We do not sell your personal information. We may share information:
    • With service providers who perform services on our behalf (e.g., hosting, analytics). These providers are bound by confidentiality obligations.
    • When required by law or to protect our rights, property, or safety.
    • With your consent or at your direction (e.g., when you choose to share content to social platforms).
    
    4. Data Retention
    -----------------
    We retain your information as long as your account is active or as needed to provide you the App. We may retain certain information to comply with legal obligations or resolve disputes.
    
    5. Your Choices
    ---------------
    • Account Information – You can access and update your account information in the App settings.
    • Deletion – You can delete your account at any time from settings. Upon deletion, we will remove your content from public view and delete personal data, except where retention is required by law.
    • Notifications – You can manage push notification preferences in settings.
    
    6. Security
    -----------
    We use industry-standard security measures to protect your information. However, no method of transmission over the Internet or electronic storage is completely secure.
    
    7. International Transfers
    --------------------------
    Your information may be transferred to and maintained on servers located outside your state or country where data protection laws may differ. We take steps to ensure adequate safeguards.
    
    8. Children’s Privacy
    ---------------------
    The App is not intended for children under 13. We do not knowingly collect personal information from children under 13. If we learn we have collected such information, we will delete it.
    
    9. Changes to This Policy
    -------------------------
    We may update this Privacy Policy from time to time. If we make material changes, we will notify you via the App or other means. Continued use of the App after changes indicates acceptance of the new policy.
    
    10. Contact Us
    --------------
    If you have any questions about this Privacy Policy, please email privacy@snareapp.com.
    """
    var body: some View {
        ScrollView {
            Text(content)
                .padding()
                .multilineTextAlignment(.leading)
        }
        .navigationTitle("Privacy Policy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationView { PrivacyPolicyView() }
} 