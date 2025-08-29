import SwiftUI

struct MonochromeBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        ZStack {
            if colorScheme == .light {
                // Light mode: clean white background with a very subtle depth
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color.white,
                        Color(.sRGB, white: 0.98, opacity: 1.0),
                        Color.white
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                RadialGradient(
                    gradient: Gradient(colors: [
                        Color.black.opacity(0.02),
                        Color.clear
                    ]),
                    center: .bottom,
                    startRadius: 0,
                    endRadius: 600
                )
                .blendMode(.multiply)
                .ignoresSafeArea()
            } else {
                // Dark mode: rich monochrome gradient
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color.black,
                        Color(.sRGB, red: 0.08, green: 0.08, blue: 0.09, opacity: 1.0),
                        Color.black
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                // Subtle vignette overlay for depth
                RadialGradient(
                    gradient: Gradient(colors: [
                        Color.white.opacity(0.06),
                        Color.clear
                    ]),
                    center: .top,
                    startRadius: 0,
                    endRadius: 600
                )
                .blendMode(.screen)
                .ignoresSafeArea()
            }
        }
    }
}

#Preview {
    MonochromeBackground()
}


