import SwiftUI

/// A star rating view that supports 0.5-step increments and drag/tap interaction.
/// Bind `rating` to a Double in the range 0…5 (increments of 0.5).
struct StarRatingSliderView: View {
    @Binding var rating: Double
    let maxRating: Int = 5
    let size: CGFloat
    let isEditable: Bool
    let onRatingChanged: ((Double) -> Void)?

    init(rating: Binding<Double>, size: CGFloat = 24, isEditable: Bool = true, onRatingChanged: ((Double) -> Void)? = nil) {
        self._rating = rating
        self.size = size
        self.isEditable = isEditable
        self.onRatingChanged = onRatingChanged
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<maxRating, id: \.self) { index in
                image(for: index)
                    .font(.system(size: size))
                    .foregroundColor(colorForStar(at: index))
                    .onTapGesture {
                        guard isEditable else { return }
                        let newRating = Double(index) + 1.0
                        rating = newRating
                        onRatingChanged?(newRating)
                    }
            }
        }
        .background(
            GeometryReader { geo in
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { gesture in
                                guard isEditable else { return }
                                let percent = max(0, min(gesture.location.x / geo.size.width, 1))
                                let raw = Double(percent) * Double(maxRating)
                                let stepped = max(0, (raw * 2).rounded() / 2)
                                if stepped != rating {
                                    rating = stepped
                                    onRatingChanged?(stepped)
                                }
                            }
                    )
            }
        )
    }

    private func image(for index: Int) -> Image {
        let lower = Double(index)
        if rating >= lower + 1 { // full star
            return Image(systemName: "star.fill")
        } else if rating >= lower + 0.5 {
            return Image(systemName: "star.leadinghalf.filled")
        } else {
            return Image(systemName: "star")
        }
    }
    
    private func colorForStar(at index: Int) -> Color {
        let lower = Double(index)
        if rating >= lower + 0.5 {
            return .yellow
        } else {
            return .gray.opacity(0.3)
        }
    }
} 