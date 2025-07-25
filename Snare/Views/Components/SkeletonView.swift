import SwiftUI

struct SkeletonView: View {
    @State private var isAnimating = false
    private let animation: Animation

    init() {
        self.animation = Animation.linear(duration: 1.5).repeatForever(autoreverses: false)
    }

    var body: some View {
        GeometryReader { geometry in
            let gradient = Gradient(colors: [
                Color(.systemGray5),
                Color(.systemGray4),
                Color(.systemGray5)
            ])
            
            let startPoint = isAnimating ? UnitPoint(x: -1, y: 0.5) : UnitPoint(x: 0, y: 0.5)
            let endPoint = isAnimating ? UnitPoint(x: 1, y: 0.5) : UnitPoint(x: 2, y: 0.5)
            
            Rectangle()
                .fill(LinearGradient(gradient: gradient, startPoint: startPoint, endPoint: endPoint))
                .onAppear {
                    // Delay the animation slightly to ensure it's visible
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        withAnimation(animation) {
                            isAnimating = true
                        }
                    }
                }
        }
    }
}

struct SkeletonView_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 20) {
            SkeletonView()
                .frame(height: 50)
                .cornerRadius(8)
            
            HStack {
                SkeletonView()
                    .frame(width: 80, height: 80)
                    .clipShape(Circle())
                VStack(alignment: .leading) {
                    SkeletonView()
                        .frame(height: 20)
                        .cornerRadius(4)
                    SkeletonView()
                        .frame(width: 150, height: 20)
                        .cornerRadius(4)
                }
            }
        }
        .padding()
    }
} 