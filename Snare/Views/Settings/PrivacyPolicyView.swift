import SwiftUI

struct PrivacyPolicyView: View {
    private let content: String = """
    Privacy Policy
    ===============
    
    Last updated: July 29, 2025
    
    Snare ("we", "our", "us") is committed to protecting your privacy. This Privacy Policy explains how we collect, use, and share information when you use the Snare mobile application (the "App").
    
    1. Information We Collect
    -------------------------
    (a) Account Information – When you create an account, we collect your name, username, email address, password, and profile information (bio, website links, profile picture).
    
    (b) User Content – We collect the content you post, including:
    • Music reviews and ratings
    • Comments and replies
    • Profile information and preferences
    • Favorites (songs, albums, artists)
    • Social interactions (follows, likes, shares)
    
    (c) Music Data – We collect and process music-related information:
    • Listening history and play counts from connected platforms
    • Music preferences and favorites
    • Playlist information
    • Music platform account connections (Spotify, Apple Music)
    
    (d) Usage Data – We collect information about your interactions with the App:
    • Pages viewed and features used
    • Time spent on different sections
    • Search queries and discovery interactions
    • Navigation patterns and preferences
    • App performance and crash data
    
    (e) Device Information – We collect:
    • Device identifiers and model information
    • Operating system and app version
    • Network connection type and IP address
    • Push notification tokens
    • Crash logs and performance metrics
    
    (f) Social Data – We collect information about your social interactions:
    • Friends and followers
    • Social recommendations and discoveries
    • Interaction patterns with other users
    • Community engagement metrics
    
    2. How We Use Information
    -------------------------
    (a) Core Services:
    • Provide and maintain the App's functionality
    • Process your music reviews and social interactions
    • Enable music platform integrations
    • Manage your account and preferences
    
    (b) Personalization and Recommendations:
    • Generate personalized music recommendations
    • Suggest new friends and tastemakers
    • Show relevant content in your feed
    • Customize your discovery experience
    
    (c) Machine Learning and AI:
    • Train recommendation algorithms using your anonymized data
    • Improve content moderation and safety features
    • Analyze trends and patterns to enhance user experience
    • Develop new features and capabilities
    
    (d) Communication:
    • Send push notifications about new music and activity
    • Provide customer support and service updates
    • Send important account and security notifications
    
    (e) Analytics and Improvement:
    • Monitor app performance and usage patterns
    • Identify and fix bugs and issues
    • Improve app design and user experience
    • Conduct research and development
    
    3. Machine Learning and Data Processing
    ---------------------------------------
    (a) Recommendation Systems – We use machine learning to:
    • Analyze your music preferences and listening patterns
    • Generate personalized song, album, and artist recommendations
    • Suggest friends and tastemakers with similar tastes
    • Predict trending music and emerging artists
    
    (b) Data Processing – Your data may be processed to:
    • Train and improve our recommendation algorithms
    • Enhance content moderation and safety systems
    • Develop new AI-powered features
    • Conduct research and analytics
    
    (c) Anonymization – When used for ML training:
    • Personal identifiers are removed or anonymized
    • Data is aggregated to protect individual privacy
    • Processing follows industry best practices
    • You can opt out of certain ML processing in settings
    
    4. How We Share Information
    ---------------------------
    We do not sell your personal information. We may share information:
    
    (a) Service Providers – With trusted third-party services:
    • Cloud hosting and infrastructure providers
    • Analytics and monitoring services
    • Customer support and communication tools
    • Music platform integration services
    
    (b) Legal Requirements – When required by law:
    • To comply with legal obligations
    • To protect our rights, property, or safety
    • To respond to lawful requests from authorities
    • To investigate potential violations of our terms
    
    (c) Business Transfers – In connection with:
    • Mergers, acquisitions, or asset sales
    • Corporate restructuring or reorganization
    • Bankruptcy or insolvency proceedings
    
    (d) With Your Consent – When you explicitly authorize:
    • Sharing content to social media platforms
    • Connecting with third-party services
    • Participating in beta testing or research
    
    5. Data Retention
    -----------------
    (a) Account Data – We retain your information:
    • While your account is active
    • For a reasonable period after account deletion
    • As needed to provide services and support
    
    (b) Specific Retention Periods:
    • Account information: Until account deletion + 30 days
    • User content: Until account deletion + 90 days
    • Usage data: 2 years for analytics and improvement
    • ML training data: Indefinitely in anonymized form
    
    (c) Legal Obligations – We may retain certain information:
    • To comply with legal requirements
    • To resolve disputes or enforce agreements
    • To maintain security and prevent fraud
    
    6. Your Rights and Choices
    -------------------------
    (a) Account Management:
    • Access and update your account information
    • Modify privacy and notification settings
    • Control music platform connections
    • Manage social preferences and visibility
    
    (b) Content Control:
    • Edit or delete your reviews and comments
    • Remove content from your profile
    • Control who can see your activity
    • Opt out of certain social features
    
    (c) Data Processing:
    • Opt out of personalized recommendations
    • Limit data used for ML training
    • Control analytics and tracking
    • Request data export or deletion
    
    (d) Communication Preferences:
    • Manage push notification settings
    • Control email communications
    • Opt out of promotional messages
    • Set communication frequency
    
    7. Security
    -----------
    (a) Protection Measures:
    • Industry-standard encryption for data in transit and at rest
    • Secure authentication and access controls
    • Regular security audits and vulnerability assessments
    • Employee training on data protection
    
    (b) Incident Response:
    • Prompt notification of security incidents
    • Investigation and remediation procedures
    • Cooperation with authorities when required
    • Support for affected users
    
    8. International Transfers
    --------------------------
    Your information may be transferred to and processed in countries other than your own. We ensure adequate safeguards through:
    • Standard contractual clauses
    • Adequacy decisions
    • Other appropriate legal mechanisms
    
    9. Children's Privacy
    ---------------------
    The App is not intended for children under 13. We do not knowingly collect personal information from children under 13. If we learn we have collected such information, we will delete it immediately.
    
    10. Third-Party Services
    ------------------------
    (a) Music Platforms – Integration with Spotify, Apple Music, etc.:
    • Subject to respective platform terms and privacy policies
    • We access only the data you authorize
    • You can revoke permissions at any time
    
    (b) Social Media – Sharing features:
    • Controlled by your privacy settings
    • Subject to respective platform policies
    • We don't control third-party data practices
    
    11. Changes to This Policy
    --------------------------
    We may update this Privacy Policy from time to time. If we make material changes:
    • We will notify you via the App or email
    • We will provide advance notice for significant changes
    • Continued use indicates acceptance of new policy
    
    12. Contact Us
    --------------
    If you have any questions about this Privacy Policy or our data practices:
    • Email: snaretestflight@gmail.com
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
    NavigationStack { PrivacyPolicyView() }
} 