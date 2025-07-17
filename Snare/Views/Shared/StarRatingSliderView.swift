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
        GeometryReader { geo in
            let fullWidth = geo.size.width
            HStack(spacing: 4) {
                ForEach(0..<maxRating, id: \.self) { index in
                    image(for: index)
                        .font(.system(size: size))
                        .foregroundColor(colorForStar(at: index))
                        .frame(width: (fullWidth - CGFloat(maxRating - 1) * 4) / CGFloat(maxRating), alignment: .center)
                }
            }
            .contentShape(Rectangle()) // Make entire width interactive
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard isEditable else { return }
                    updateRating(with: value.location.x, in: fullWidth)
                }
                .onEnded { value in
                    guard isEditable else { return }
                    updateRating(with: value.location.x, in: fullWidth)
                }
            )
        }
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

    private func updateRating(with locationX: CGFloat, in width: CGFloat) {
        let clampedX = max(0, min(locationX, width))
        let raw = Double(clampedX / width) * Double(maxRating)
        let stepped = (raw * 2).rounded() / 2 // 0.5 increments
        if stepped != rating {
            rating = stepped
            onRatingChanged?(stepped)
        }
    }
} 