import SwiftUI
import UIKit

// MARK: - Review Share Sheet
struct ReviewShareSheet: View {
    let review: UserFavorite
    let onDismiss: () -> Void
    
    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                // Header
                HStack {
                    Button("Cancel") {
                        onDismiss()
                    }
                    .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    Text("Share Review")
                        .font(.system(size: 17, weight: .semibold))
                    
                    Spacer()
                    
                    // Placeholder for balance
                    Text("Cancel")
                        .foregroundColor(.clear)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                
                Divider()
                
                // Share options
                VStack(spacing: 20) {
                    ShareOption(
                        icon: "square.and.arrow.up",
                        title: "Share via System Sheet",
                        subtitle: "Share using iOS share sheet"
                    ) {
                        shareViaSystemSheet()
                    }
                    
                    ShareOption(
                        icon: "link",
                        title: "Copy Link",
                        subtitle: "Copy review link to clipboard"
                    ) {
                        copyReviewLink()
                    }
                    
                    ShareOption(
                        icon: "message",
                        title: "Share via Messages",
                        subtitle: "Send to friends via Messages"
                    ) {
                        shareViaMessages()
                    }
                }
                .padding(.horizontal, 20)
                
                Spacer()
            }
            .navigationBarHidden(true)
        }
    }
    
    private func shareViaSystemSheet() {
        let shareText = generateShareText()
        let activityVC = UIActivityViewController(activityItems: [shareText], applicationActivities: nil)
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(activityVC, animated: true)
        }
        
        onDismiss()
    }
    
    private func copyReviewLink() {
        let shareText = generateShareText()
        UIPasteboard.general.string = shareText
        onDismiss()
    }
    
    private func shareViaMessages() {
        let shareText = generateShareText()
        if let url = URL(string: "sms:?body=\(shareText.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")") {
            UIApplication.shared.open(url)
        }
        onDismiss()
    }
    
    private func generateShareText() -> String {
        let title = review.title ?? "Unknown"
        let artist = review.artist ?? "Unknown Artist"
        let reviewText = review.review ?? ""
        let ratingText = review.rating != nil ? " (\(review.rating!)/5 ⭐)" : ""
        
        return "Check out this review of \"\(title)\" by \(artist)\(ratingText): \(reviewText)"
    }
}

// MARK: - Share Option View
struct ShareOption: View {
    let icon: String
    let title: String
    let subtitle: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.blue)
                    .frame(width: 32, height: 32)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.primary)
                    
                    Text(subtitle)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(.systemGray6))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
} 