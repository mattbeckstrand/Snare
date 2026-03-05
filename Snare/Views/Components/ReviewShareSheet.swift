import SwiftUI
import UIKit

// MARK: - Unified Share Sheet
struct UnifiedShareSheet: View {
    enum ShareContent {
        case review(UserFavorite)
        case discovery(Discovery)
        
        var title: String {
            switch self {
            case .review(let review): return review.title ?? "Unknown"
            case .discovery(let discovery): return discovery.title ?? "Unknown"
            }
        }
        
        var artist: String {
            switch self {
            case .review(let review): return review.artist ?? "Unknown Artist"
            case .discovery(let discovery): return discovery.artist ?? "Unknown Artist"
            }
        }
        
        var message: String? {
            switch self {
            case .review(let review): return review.review
            case .discovery(let discovery): return discovery.message
            }
        }
        
        var rating: Double? {
            switch self {
            case .review(let review): return review.rating
            case .discovery: return nil
            }
        }
        
        var id: UUID {
            switch self {
            case .review(let review): return review.id
            case .discovery(let discovery): return discovery.id
            }
        }
        
        var type: String {
            switch self {
            case .review: return "review"
            case .discovery: return "discovery"
            }
        }
    }
    
    let content: ShareContent
    let onDismiss: () -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 16) {
                // Handle bar
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(Color(.systemGray4))
                    .frame(width: 36, height: 5)
                    .padding(.top, 8)
                
                // Title
                Text("Share")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
            }
            .padding(.bottom, 24)
            
            // Share options grid
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 4), spacing: 24) {
                // System Share Sheet
                ShareOption(
                    icon: "square.and.arrow.up",
                    title: "Share via...",
                    backgroundColor: Color(.systemGray5)
                ) {
                    shareViaSystemSheet()
                }
                
                // Copy Link
                ShareOption(
                    icon: "link",
                    title: "Copy Link",
                    backgroundColor: Color(.systemGray5)
                ) {
                    copyLink()
                }
                
                // Messages
                ShareOption(
                    icon: "message.fill",
                    title: "Messages",
                    backgroundColor: Color.green
                ) {
                    shareViaMessages()
                }
            }
            .padding(.horizontal, 20)
            
            Spacer()
        }
        .background(Color(.systemBackground))
        .cornerRadius(16, corners: [.topLeft, .topRight])
        .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: -5)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
    
    private func shareViaSystemSheet() {
        let shareText = generateShareText()
        let appLink = "https://snaremusic.app/\(content.type)/\(content.id)"
        
        // Create activity items array with both text and URL
        guard let appURL = URL(string: appLink) else { return }
        let activityItems: [Any] = [shareText, appURL]
        
        let activityVC = UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
        
        // Exclude some activity types that don't make sense
        activityVC.excludedActivityTypes = [
            .assignToContact,
            .addToReadingList,
            .openInIBooks,
            .markupAsPDF
        ]
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(activityVC, animated: true)
        }
        
        onDismiss()
    }
    
    private func copyLink() {
        let appLink = "https://snaremusic.app/\(content.type)/\(content.id)"
        UIPasteboard.general.string = appLink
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
        let title = content.title
        let artist = content.artist
        let message = content.message ?? ""
        let ratingText = content.rating != nil ? " (\(formatRating(content.rating!))/5 ⭐)" : ""
        let appLink = "https://snaremusic.app/\(content.type)/\(content.id)"
        
        var shareText = "Check out this \(content.type) of \"\(title)\" by \(artist)\(ratingText)"
        
        if !message.isEmpty {
            shareText += ": \(message)"
        }
        
        shareText += "\n\nListen on Snare: \(appLink)"
        
        return shareText
    }
    
    private func formatRating(_ rating: Double) -> String {
        let rounded = round(rating * 10) / 10 // Round to 1 decimal place
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(rounded))"
        } else {
            return String(format: "%.1f", rounded)
        }
    }
}

// MARK: - Share Option View
struct ShareOption: View {
    let icon: String
    let title: String
    let backgroundColor: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                // Circular icon
                ZStack {
                    Circle()
                        .fill(backgroundColor)
                        .frame(width: 60, height: 60)
                    
                    Image(systemName: icon)
                        .font(.system(size: 24, weight: .medium))
                        .foregroundColor(backgroundColor == Color.green ? .white : .primary)
                }
                
                // Title
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Review Share Sheet (for backward compatibility)
struct ReviewShareSheet: View {
    let review: UserFavorite
    let onDismiss: () -> Void
    
    var body: some View {
        UnifiedShareSheet(
            content: .review(review),
            onDismiss: onDismiss
        )
    }
}

// MARK: - Discovery Share Sheet
struct DiscoveryShareSheet: View {
    let discovery: Discovery
    let onDismiss: () -> Void
    
    var body: some View {
        UnifiedShareSheet(
            content: .discovery(discovery),
            onDismiss: onDismiss
        )
    }
}

 