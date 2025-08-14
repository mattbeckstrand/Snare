import SwiftUI

// MARK: - Loading Indicator Modifier
struct LoadingIndicatorModifier: ViewModifier {
    let isLoading: Bool
    
    func body(content: Content) -> some View {
        content
            .opacity(isLoading ? 0.6 : 1.0)
            .scaleEffect(isLoading ? 0.95 : 1.0)
            .animation(.easeInOut(duration: 0.3).repeatForever(autoreverses: true), value: isLoading)
    }
}
