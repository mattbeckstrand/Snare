import SwiftUI

/// A small pop-up with an arrow that points to the floating "plus" button.
struct PlusButtonHintOverlay: View {
    let buttonFrame: CGRect
    var onDismiss: () -> Void

    var body: some View {
        GeometryReader { geo in
            let bubbleWidth: CGFloat = 220
            let half = bubbleWidth / 2
            let clampedX = min(max(half + 8, buttonFrame.midX), geo.size.width - half - 8)
            let centerY = buttonFrame.minY - 70
            
            VStack(spacing: 8) {
            Text("Tap here to write your first review")
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true) // Prevents text from being cut off
                .multilineTextAlignment(.center)
                .padding(12)
                .background(Color.accentColor)
                .foregroundColor(.white)
                .cornerRadius(10)
                .shadow(color: .black.opacity(0.2), radius: 5, x: 0, y: 2)

            Image(systemName: "arrow.down")
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(.accentColor)
                .shadow(color: .black.opacity(0.15), radius: 3, x: 0, y: 2)
            }
            .frame(width: bubbleWidth)
            .position(x: clampedX, y: centerY)
            .transition(.opacity.combined(with: .scale(scale: 0.9)))
        }
    }
}

struct PlusButtonHintOverlay_Previews: PreviewProvider {
    static var previews: some View {
        PlusButtonHintOverlay(
            buttonFrame: CGRect(x: 300, y: 700, width: 56, height: 56),
            onDismiss: {}
        )
    }
}
