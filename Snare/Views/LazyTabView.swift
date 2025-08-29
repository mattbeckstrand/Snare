import SwiftUI

/// PHASE 2 OPTIMIZATION: Lazy tab loading to improve performance
struct LazyTabView<Content: View>: View {
    @Binding var selection: Int
    let content: Content
    
    init(selection: Binding<Int>, @ViewBuilder content: () -> Content) {
        self._selection = selection
        self.content = content()
    }
    
    var body: some View {
        TabView(selection: $selection) {
            content
        }
    }
}

/// PHASE 2 OPTIMIZATION: Lazy tab content that only loads when selected
struct LazyTabContent<Content: View>: View {
    let isSelected: Bool
    let content: () -> Content
    
    init(isSelected: Bool, @ViewBuilder content: @escaping () -> Content) {
        self.isSelected = isSelected
        self.content = content
    }
    
    var body: some View {
        Group {
            if isSelected {
                // Emit diagnostic when selected content is built
                content()
                    .onAppear { print("[LazyTabContent] content onAppear (isSelected=true)") }
                    .onDisappear { print("[LazyTabContent] content onDisappear (isSelected=true)") }
            } else {
                // Show a minimal placeholder to maintain tab structure
                Color.clear
                    .onAppear { print("[LazyTabContent] placeholder onAppear (isSelected=false)") }
                    .onDisappear { print("[LazyTabContent] placeholder onDisappear (isSelected=false)") }
            }
        }
    }
} 