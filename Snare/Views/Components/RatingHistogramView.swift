import SwiftUI

/// Reusable histogram + average-rating view used across song, album, and artist detail screens.
/// Pass in the average rating (0-5), the total number of ratings, and a distribution map keyed by
/// half-star steps (e.g. 0.5, 1.0 … 5.0) -> count.
struct RatingHistogramView: View {
    let averageRating: Double
    let totalRatings: Int
    let ratingDistribution: [Double: Int]
    
    private let ratingSteps: [Double] = (1...10).map { Double($0) / 2.0 } // 0.5 … 5.0
    
    private var percentages: [Double] {
        guard totalRatings > 0 else { return Array(repeating: 0, count: 10) }
        return ratingSteps.map { step in
            Double(ratingDistribution[step] ?? 0) / Double(totalRatings)
        }
    }
    
    var body: some View {
        let barMaxHeight: CGFloat = 50
        HStack(alignment: .bottom, spacing: 8) {
            // 1-star marker (visual cue)
            Image(systemName: "star.fill")
                .foregroundColor(.accentColor)
                .font(.system(size: 12))
            
            // Histogram bars
            GeometryReader { geo in
                let totalSpacing: CGFloat = 2 * 9 // 10 bars – 9 gaps
                let barWidth: CGFloat = max(12, (geo.size.width - totalSpacing) / 10)
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(0..<10) { idx in
                        Rectangle()
                            .fill(Color.accentColor)
                            .frame(width: barWidth, height: percentages[idx] * barMaxHeight)
                            .cornerRadius(2)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .overlay(
                    Rectangle()
                        .frame(height: 1)
                        .foregroundColor(Color(.systemGray4)),
                    alignment: .bottomLeading
                )
            }
            .frame(height: barMaxHeight)
            
            // Average rating & 5-star marker
            VStack(spacing: 4) {
                Text(String(format: "%.1f", averageRating))
                    .font(.title3.bold())
                HStack(spacing: 2) {
                    ForEach(0..<5) { _ in
                        Image(systemName: "star.fill")
                            .foregroundColor(.accentColor)
                            .font(.system(size: 9))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
} 