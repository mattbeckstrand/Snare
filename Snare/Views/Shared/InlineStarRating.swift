import SwiftUI

/// Read-only half-star rating display with configurable size.
/// Renders 0.0–5.0 ratings with filled, half-filled, and empty stars.
struct InlineStarRating: View {
    let rating: Double
    var size: CGFloat = 14
    var spacing: CGFloat = 4
    var filledColor: Color = .yellow
    var emptyColor: Color = .gray.opacity(0.3)

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(0..<5, id: \.self) { index in
                let starValue = Double(index) + 1.0
                let symbol: String = {
                    if rating >= starValue {
                        return "star.fill"
                    } else if rating >= starValue - 0.5 {
                        return "star.leadinghalf.filled"
                    } else {
                        return "star"
                    }
                }()
                Image(systemName: symbol)
                    .font(.system(size: size))
                    .foregroundColor(symbol == "star" ? emptyColor : filledColor)
            }
        }
    }
}
