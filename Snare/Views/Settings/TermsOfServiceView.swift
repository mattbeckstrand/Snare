import SwiftUI

struct TermsOfServiceView: View {
    private let content: String = """
    Terms of Service
    =================
    
    Last updated: July 29, 2025
    
    1. Acceptance of Terms
    ----------------------
    By accessing or using Snare (the "App"), you agree to be bound by these Terms of Service ("Terms"). If you do not agree to these Terms, please do not use the App.
    
    2. Eligibility
    --------------
    You must be at least 13 years old (or the minimum legal age in your jurisdiction) to use the App. By using the App, you represent that you meet this requirement.
    
    3. Your Account
    ---------------
    You are responsible for maintaining the confidentiality of your account credentials and for all activities that occur under your account. Notify us immediately of any unauthorized use of your account.
    
    4. User Content and Zero-Tolerance Policy
    -----------------------------------------
    (a) Ownership – You retain ownership of the content you submit ("User Content"), including reviews, comments, ratings, and profile information. By posting User Content, you grant Snare a worldwide, non-exclusive, royalty-free license to use, display, reproduce, modify, and distribute your User Content solely for the purpose of operating and improving the App, including for machine learning and recommendation systems.
    
    (b) Zero-Tolerance for Objectionable Content and Abusive Users – Snare maintains a ZERO-TOLERANCE policy for objectionable content and abusive users. We are committed to maintaining a safe, respectful, and inclusive community for all users. You agree not to post content that is:
    • Illegal, infringing, defamatory, hateful, or otherwise objectionable
    • Violates copyright, trademark, or other intellectual property rights
    • Contains personal information of others without consent
    • Promotes violence, harassment, or discrimination
    • Contains spam, malware, or other harmful content
    • Violates any applicable laws or regulations
    • Contains explicit sexual content, nudity, or pornography
    • Promotes self-harm or harm to others
    • Contains threats, intimidation, or bullying
    • Impersonates others or misrepresents your identity
    • Contains excessive profanity or vulgar language
    
    (c) Enforcement – We reserve the right to immediately remove any User Content that violates these Terms or applicable law. Users who post objectionable content or engage in abusive behavior may have their accounts suspended or permanently terminated without warning. We also reserve the right to report violations to appropriate law enforcement authorities when necessary.
    
    (d) Reporting – We encourage all users to report objectionable content and abusive users through the in-app reporting mechanisms. All reports are reviewed by our moderation team, and appropriate action will be taken in accordance with our zero-tolerance policy.
    
    5. Music Platform Integration
    -----------------------------
    (a) Third-Party Services – The App integrates with third-party music platforms (e.g., Spotify, Apple Music). Your use of these integrations is subject to the respective platform's terms of service and privacy policies.
    
    (b) Music Data – We may collect and process your music listening data from connected platforms to provide personalized features, recommendations, and social features. This includes play counts, listening history, and music preferences.
    
    (c) Platform Permissions – You authorize us to access your music platform data according to the permissions you grant. You can revoke these permissions at any time through your device settings or the respective music platform.
    
    6. Machine Learning and Recommendations
    ---------------------------------------
    (a) Data Processing – We use machine learning algorithms to analyze your music preferences, listening patterns, and social interactions to provide personalized recommendations, discover new music, and improve your experience.
    
    (b) Training Data – Your anonymized and aggregated data may be used to train and improve our recommendation systems, content moderation tools, and other AI-powered features.
    
    (c) Transparency – While we use ML to enhance your experience, all recommendations are suggestions only. You maintain full control over your music choices and can opt out of certain personalized features in settings.
    
    7. Acceptable Use
    ----------------
    You agree not to:
    • Misuse the App or attempt to gain unauthorized access
    • Use automated means to access or interact with the App
    • Reverse engineer, decompile, or attempt to discover the source code
    • Interfere with the proper working of the App or servers
    • Attempt to manipulate ratings, reviews, or recommendation systems
    • Create multiple accounts to artificially inflate engagement
    • Use the App for commercial purposes without authorization
    • Engage in any form of harassment, bullying, or abusive behavior
    • Attempt to circumvent content moderation or reporting systems
    
    8. Intellectual Property
    ------------------------
    Snare and its licensors own all right, title, and interest in and to the App and its content, excluding User Content. All trademarks, logos, and service marks displayed in the App are the property of their respective owners.
    
    9. Termination
    --------------
    We may suspend or terminate your access to the App at any time, with or without notice, for conduct that we believe violates these Terms or is harmful to other users or the App. This includes, but is not limited to, posting objectionable content, engaging in abusive behavior, or violating our zero-tolerance policy. Upon termination, your right to use the App ceases immediately.
    
    10. Disclaimer of Warranties
    ----------------------------
    The App is provided "as-is" and "as available". We disclaim all warranties, express or implied, including warranties of merchantability, fitness for a particular purpose, and non-infringement. We do not warrant that the App will be uninterrupted, error-free, or secure.
    
    11. Limitation of Liability
    ---------------------------
    To the fullest extent permitted by law, Snare shall not be liable for any indirect, incidental, consequential, special, or punitive damages, or any loss of profits or revenues, arising out of or related to your use of the App, including but not limited to:
    • Loss of data or content
    • Interruption of service
    • Inaccurate recommendations or content
    • Third-party platform issues
    • Security breaches or data incidents
    
    12. Indemnification
    -------------------
    You agree to indemnify and hold Snare, its affiliates, and their officers, directors, employees, and agents harmless from any claims, damages, or expenses arising from your use of the App, violation of these Terms, or infringement of any third-party rights.
    
    13. Governing Law and Dispute Resolution
    ----------------------------------------
    These Terms shall be governed by and construed in accordance with the laws of the State of California, without regard to its conflict-of-law principles. You agree that any dispute arising under these Terms will be resolved exclusively in the state or federal courts located in San Francisco County, California.
    
    14. Changes to These Terms
    --------------------------
    We may update these Terms from time to time. If we make material changes, we will notify you via the App, email, or other means. Your continued use of the App after the effective date of any changes constitutes acceptance of the new Terms.
    
    15. Contact Us
    --------------
    If you have any questions about these Terms, please email snaretestflight@gmail.com.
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
    NavigationStack { TermsOfServiceView() }
} 