import SwiftUI

struct TermsOfServiceView: View {
    private let content: String = """
    Terms of Service
    =================
    
    Last updated: July 17, 2025
    
    1. Acceptance of Terms
    ----------------------
    By accessing or using Snare (the “App”), you agree to be bound by these Terms of Service ("Terms"). If you do not agree to these Terms, please do not use the App.
    
    2. Eligibility
    --------------
    You must be at least 13 years old (or the minimum legal age in your jurisdiction) to use the App. By using the App, you represent that you meet this requirement.
    
    3. Your Account
    ---------------
    You are responsible for maintaining the confidentiality of your account credentials and for all activities that occur under your account. Notify us immediately of any unauthorized use of your account.
    
    4. User Content
    ---------------
    (a) Ownership – You retain ownership of the content you submit (“User Content”). By posting User Content, you grant Snare a worldwide, non-exclusive, royalty-free license to use, display, reproduce, modify, and distribute your User Content solely for the purpose of operating and improving the App.
    
    (b) Prohibited Content – You agree not to post content that is illegal, infringing, defamatory, hateful, or otherwise objectionable. We reserve the right to remove any User Content that violates these Terms or applicable law.
    
    5. Acceptable Use
    ----------------
    You agree not to (i) misuse the App; (ii) access or use the App using automated means; (iii) reverse engineer or otherwise attempt to discover the source code; or (iv) interfere with the proper working of the App.
    
    6. Intellectual Property
    ------------------------
    Snare and its licensors own all right, title, and interest in and to the App and its content, excluding User Content. All trademarks, logos, and service marks displayed in the App are the property of their respective owners.
    
    7. Termination
    --------------
    We may suspend or terminate your access to the App at any time, with or without notice, for conduct that we believe violates these Terms or is harmful to other users or the App.
    
    8. Disclaimer of Warranties
    ---------------------------
    The App is provided “as-is” and “as available”. We disclaim all warranties, express or implied, including warranties of merchantability, fitness for a particular purpose, and non-infringement. We do not warrant that the App will be uninterrupted or error-free.
    
    9. Limitation of Liability
    --------------------------
    To the fullest extent permitted by law, Snare shall not be liable for any indirect, incidental, consequential, special, or punitive damages, or any loss of profits or revenues, arising out of or related to your use of the App.
    
    10. Indemnification
    -------------------
    You agree to indemnify and hold Snare, its affiliates, and their officers, directors, employees, and agents harmless from any claims, damages, or expenses arising from your use of the App or violation of these Terms.
    
    11. Governing Law
    ----------------
    These Terms shall be governed by and construed in accordance with the laws of the State of California, without regard to its conflict-of-law principles. You agree that any dispute arising under these Terms will be resolved exclusively in the state or federal courts located in San Francisco County, California.
    
    12. Changes to These Terms
    -------------------------
    We may update these Terms from time to time. If we make material changes, we will notify you via the App or other means. Your continued use of the App after the effective date of any changes constitutes acceptance of the new Terms.
    
    13. Contact Us
    --------------
    If you have any questions about these Terms, please email support@snareapp.com.
    """
    var body: some View {
        ScrollView {
            Text(content)
                .padding()
                .multilineTextAlignment(.leading)
        }
        .navigationTitle("Terms of Service")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationView { TermsOfServiceView() }
} 