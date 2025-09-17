import SwiftUI

/// Reusable histogram + average-rating view used across song, album, and artist detail screens.
/// Pass in the average rating (0-5), the total number of ratings, and a distribution map keyed by
/// half-star steps (e.g. 0.5, 1.0 … 5.0) -> count.
struct RatingHistogramView: View {
    let averageRating: Double
    let totalRatings: Int
    let ratingDistribution: [Double: Int]
    
    private let ratingSteps: [Double] = (1...10).map { Double($0) / 2.0 } // 0.5 … 5.0
    
    var body: some View {
        let barMaxHeight: CGFloat = 40
        let counts: [Int] = ratingSteps.map { step in
            ratingDistribution[step] ?? 0
        }
        let maxCount: Int = counts.max() ?? 0
        
        HStack(alignment: .bottom, spacing: 8) {
            // 1-star marker (left)
            Image(systemName: "star.fill")
                .foregroundColor(.yellow)
                .font(.system(size: 12))

            // Histogram bars
            GeometryReader { geo in
                let totalSpacing: CGFloat = 2 * 9 // 10 bars – 9 gaps
                let barWidth: CGFloat = max(12, (geo.size.width - totalSpacing) / 10)
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(0..<10) { idx in
                        let count = counts[idx]
                        let height: CGFloat = {
                            guard maxCount > 0 else { return 0 }
                            let normalized = CGFloat(count) / CGFloat(maxCount)
                            let scaled = normalized * barMaxHeight
                            return count > 0 ? max(2, scaled) : 0
                        }()
                        Rectangle()
                            .fill(Color(.systemGray))
                            .frame(width: barWidth, height: height)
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

            // 5-star marker (right) — no numeric average
            HStack(spacing: 2) {
                ForEach(0..<5) { _ in
                    Image(systemName: "star.fill")
                        .foregroundColor(.yellow)
                        .font(.system(size: 12))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
} 

/// Compact stats row that mirrors the reference design: shows only
/// average rating and the current user's rating. Intentionally hides
/// total ratings to de-emphasize volume metrics.
struct RatingStatsRow: View {
    let averageRating: Double
    let userRating: Double?

    var body: some View {
        HStack(spacing: 12) {
            // Average Rating
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "star.fill")
                        .foregroundColor(.yellow)
                    Text(String(format: "%.1f / 5", averageRating))
                }
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.primary)
                Text("Average Rating")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity)

            // Your Rating
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: userRating ?? 0 > 0 ? "star.fill" : "star")
                    Text(formattedUserRating)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.primary)
                Text("Your Rating")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(.systemGray6))
        )
    }

    private var formattedUserRating: String {
        guard let val = userRating, val > 0 else { return "—" }
        return String(format: "%.1f / 5", val)
    }
}