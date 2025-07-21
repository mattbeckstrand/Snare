import SwiftUI
import UIKit

// Custom extension for Color to support hex values
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }

    static let amber = Color(red: 1.0, green: 0.75, blue: 0.0)
}

// Custom extension for View to support cornerRadius with corners
extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}

// Custom shape for rounded corners
struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}

// Make String conform to Identifiable for use with .sheet(item:)
extension String: Identifiable {
    public var id: String { self }
}

// MARK: - Rating Formatting
extension View {
    /// Formats a rating to show decimal values when they exist, whole numbers when they're integers
    func formatRating(_ rating: Double) -> String {
        let rounded = round(rating * 10) / 10 // Round to 1 decimal place
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(rounded))"
        } else {
            return String(format: "%.1f", rounded)
        }
    }
}

// MARK: - Swipe to Go Back Gesture
extension View {
    /// Adds a swipe-to-go-back gesture that works universally across the app
    /// This gesture only triggers when swiping from the left edge of the screen
    func swipeToGoBack() -> some View {
        self.modifier(SwipeToGoBackModifier())
    }
}

struct SwipeToGoBackModifier: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    @GestureState private var dragOffset = CGSize.zero
    
    func body(content: Content) -> some View {
        content
            .gesture(
                DragGesture()
                    .updating($dragOffset) { value, state, _ in
                        // Only allow gesture from left edge (first 20 points)
                        if value.startLocation.x < 20 && value.translation.width > 0 {
                            state = value.translation
                        }
                    }
                    .onEnded { value in
                        // Trigger dismiss if swiped right more than 100 points
                        if value.startLocation.x < 20 && value.translation.width > 100 {
                            dismiss()
                        }
                    }
            )
    }
} 