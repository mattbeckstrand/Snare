import SwiftUI

struct BrandLogoView: View {
    var size: CGFloat = 120
    var body: some View {
        ZStack {
            // App icon-like rounded container with subtle gloss
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(
                    LinearGradient(
                        gradient: Gradient(colors: [
                            Color(.sRGB, white: 0.12, opacity: 1.0),
                            Color(.sRGB, white: 0.06, opacity: 1.0)
                        ]),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.5), radius: 16, x: 0, y: 8)

            // Snare logo rounded to match the app icon shape
            Image("logo_bw")
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: size * 0.20, style: .continuous))
                .padding(size * 0.16)
        }
        .frame(width: size, height: size)
    }
}

#Preview {
    VStack(spacing: 20) {
        BrandLogoView(size: 120)
        BrandLogoView(size: 72)
    }
    .padding()
    .background(Color.black)
}


