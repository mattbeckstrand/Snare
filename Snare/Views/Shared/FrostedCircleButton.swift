import SwiftUI

/// A circular frosted-glass button with an SF Symbol.
struct FrostedCircleButton: View {
    let systemName: String
    var size: CGFloat = 56
    var iconSize: CGFloat = 24
    var action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundColor(.primary)
                .frame(width: size, height: size)
                .background(
                    .ultraThinMaterial,
                    in: Circle()
                )
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
                )
                .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

#Preview {
    FrostedCircleButton(systemName: "plus") {}
        .padding()
        .background(Color(.systemBackground))
} 