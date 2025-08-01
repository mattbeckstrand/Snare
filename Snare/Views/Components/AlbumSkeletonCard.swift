import SwiftUI

struct AlbumSkeletonCard: View {
    var body: some View {
        VStack(spacing: 6) {
            // Album artwork skeleton
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.gray.opacity(0.3))
                .aspectRatio(1, contentMode: .fill)
                .shimmer()
            
            // Title skeleton
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.gray.opacity(0.3))
                .frame(height: 16)
                .shimmer()
            
            // Artist skeleton
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.gray.opacity(0.2))
                .frame(height: 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .shimmer()
        }
    }
}

// Simple shimmer effect
extension View {
    func shimmer() -> some View {
        self.overlay(
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [Color.clear, Color.white.opacity(0.4), Color.clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .rotationEffect(.degrees(30))
                .offset(x: -200)
                .animation(
                    Animation.linear(duration: 1.5)
                        .repeatForever(autoreverses: false),
                    value: UUID()
                )
        )
        .clipped()
    }
}

struct AlbumSkeletonCard_Previews: PreviewProvider {
    static var previews: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 16) {
            ForEach(0..<4, id: \.self) { _ in
                AlbumSkeletonCard()
            }
        }
        .padding()
    }
}