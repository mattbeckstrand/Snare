import SwiftUI

// MARK: - Loading Indicator Modifier
struct LoadingIndicatorModifier: ViewModifier {
    let isLoading: Bool

    func body(content: Content) -> some View {
        content
            .overlay {
                if isLoading {
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .ignoresSafeArea()
                        .transition(.opacity)
                }
            }
            .animation(.snareStateChange, value: isLoading)
    }
}
