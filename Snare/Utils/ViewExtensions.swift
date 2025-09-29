import SwiftUI
import UIKit

// Custom extension for Color to support hex values
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }

    static let amber = Color(red: 1.0, green: 0.75, blue: 0.0)
}

// Custom extension for View to support cornerRadius with corners
extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
    
    /// Debug helper to log the rendered size of a view once it appears and when it changes.
    /// Uses print statements as requested for lightweight diagnostics.
    func debugSize(_ label: String) -> some View {
        self.background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear {
                        let size = proxy.size
                    
                    }
            }
        )
    }
}

// Custom shape for rounded corners
struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}

// Make String conform to Identifiable for use with .sheet(item:)
extension String: Identifiable {
    public var id: String { self }
}

// MARK: - Rating Formatting
extension View {
    /// Formats a rating to show decimal values when they exist, whole numbers when they're integers
    func formatRating(_ rating: Double) -> String {
        let rounded = round(rating * 10) / 10 // Round to 1 decimal place
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(rounded))"
        } else {
            return String(format: "%.1f", rounded)
        }
    }
}

// MARK: - Swipe to Go Back Gesture
extension View {
    /// Adds a swipe-to-go-back gesture that works universally across the app
    /// This gesture only triggers when swiping from the left edge of the screen
    func swipeToGoBack() -> some View {
        self.modifier(SwipeToGoBackModifier())
    }
}

struct SwipeToGoBackModifier: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    @GestureState private var dragOffset = CGSize.zero
    @State private var isDragging = false
    
    func body(content: Content) -> some View {
        content
            .offset(x: dragOffset.width > 0 ? dragOffset.width * 0.3 : 0, y: 0)
            .opacity(1.0 - (dragOffset.width > 0 ? min(dragOffset.width / 200, 0.3) : 0))
            .scaleEffect(1.0 - (dragOffset.width > 0 ? min(dragOffset.width / 400, 0.05) : 0))
            .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.86, blendDuration: 0.25), value: dragOffset)
            .simultaneousGesture(
                DragGesture(minimumDistance: 10, coordinateSpace: .local)
                    .updating($dragOffset) { value, state, _ in
                        // Increase edge detection area and make it more sensitive
                        if value.startLocation.x < 50 && value.translation.width > 5 {
                            state = value.translation
                        }
                    }
                    .onChanged { _ in
                        isDragging = true
                    }
                    .onEnded { value in
                        isDragging = false
                        
                        // Reduce threshold for easier dismissal and add velocity check
                        let shouldDismiss = (value.startLocation.x < 50 && 
                                           value.translation.width > 50) || 
                                           (value.startLocation.x < 100 && 
                                           value.translation.width > 30 && 
                                           abs(value.velocity.width) > 500)
                        
                        if shouldDismiss {
                            // Animate out smoothly
                            withAnimation(.easeInOut(duration: 0.3)) {
                                // The dismiss() will be called after the animation
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                dismiss()
                            }
                        } else {
                            // Animate back to original position
                            withAnimation(.interactiveSpring(response: 0.35, dampingFraction: 0.86, blendDuration: 0.25)) {
                                // The offset will automatically animate back to 0
                            }
                        }
                    }
            )
    }
} 

// MARK: - Keyboard Dismissal Helper
extension View {
    /// Hides the keyboard for the current key window.
    func hideKeyboard() {
        #if canImport(UIKit)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        #endif
    }

    /// Dismisses the keyboard when the user performs a downward swipe gesture.
    /// - Parameter threshold: Minimum vertical movement before the gesture triggers. Default is 20 points.
    /// - Returns: A view that detects a downward drag to hide the keyboard.
    func dismissKeyboardOnSwipeDown(threshold: CGFloat = 20) -> some View {
        // Use simultaneousGesture so we don't block existing gestures like scrolling.
        self.simultaneousGesture(
            DragGesture(minimumDistance: threshold)
                .onEnded { value in
                    // Ensure the drag was primarily vertical and downward.
                    if value.translation.height > abs(value.translation.width) && value.translation.height > threshold {
                        hideKeyboard()
                    }
                }
        )
    }
} 

// MARK: - Custom Refreshable Modifier
struct CustomRefreshableModifier: ViewModifier {
    let action: () async -> Void
    @State private var isRefreshing = false
    
    func body(content: Content) -> some View {
        content
            .overlay(
                // Custom refresh indicator that doesn't show gray overlay
                VStack {
                    if isRefreshing {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle())
                            .scaleEffect(1.2)
                            .padding()
                            .background(Color.clear)
                            .transition(.opacity)
                    }
                    Spacer()
                }
                .animation(.easeInOut(duration: 0.2), value: isRefreshing)
            )
            .gesture(
                DragGesture()
                    .onChanged { value in
                        // Show refresh indicator when pulled down
                        if value.translation.height > 50 && !isRefreshing {
                            withAnimation {
                                isRefreshing = true
                            }
                        }
                    }
                    .onEnded { value in
                        // Trigger refresh when pulled down significantly
                        if value.translation.height > 100 {
                            Task {
                                await action()
                                withAnimation {
                                    isRefreshing = false
                                }
                            }
                        } else {
                            withAnimation {
                                isRefreshing = false
                            }
                        }
                    }
            )
    }
}

extension View {
    func customRefreshable(action: @escaping () async -> Void) -> some View {
        modifier(CustomRefreshableModifier(action: action))
    }
}

// MARK: - Whitespace-Preserving Markdown Parser
extension AttributedString {
    /// Creates an AttributedString from Markdown text while preserving all whitespace (spaces, newlines, etc.)
    /// Supports bold (**text**) and italic (*text*) formatting.
    /// - Parameter markdownText: The markdown text to parse
    /// - Returns: An AttributedString with formatting applied and whitespace preserved
    init(markdownPreservingWhitespace markdownText: String) {
        var result = AttributedString()
        var index = 0
        let chars = Array(markdownText)
        
        while index < chars.count {
            // Check for bold-italic (***text***)
            if index + 6 < chars.count && 
               chars[index] == "*" && chars[index + 1] == "*" && chars[index + 2] == "*" {
                // Found opening ***
                if let closeIndex = Self.findClosingMarker(in: chars, from: index + 3, marker: "***") {
                    let content = String(chars[(index + 3)..<closeIndex])
                    if !content.isEmpty {
                        var styled = AttributedString(content)
                        styled.font = .body.bold().italic()
                        result.append(styled)
                        index = closeIndex + 3
                        continue
                    }
                }
            }
            
            // Check for bold (**text**)
            if index + 4 < chars.count && 
               chars[index] == "*" && chars[index + 1] == "*" && 
               (index + 2 >= chars.count || chars[index + 2] != "*") {
                // Found opening **
                if let closeIndex = Self.findClosingMarker(in: chars, from: index + 2, marker: "**") {
                    let content = String(chars[(index + 2)..<closeIndex])
                    if !content.isEmpty {
                        var styled = AttributedString(content)
                        styled.font = .body.bold()
                        result.append(styled)
                        index = closeIndex + 2
                        continue
                    }
                }
            }
            
            // Check for italic (*text*)
            if index + 2 < chars.count && 
               chars[index] == "*" && 
               (index + 1 >= chars.count || chars[index + 1] != "*") {
                // Found opening *
                if let closeIndex = Self.findClosingMarker(in: chars, from: index + 1, marker: "*") {
                    let content = String(chars[(index + 1)..<closeIndex])
                    if !content.isEmpty {
                        var styled = AttributedString(content)
                        styled.font = .body.italic()
                        result.append(styled)
                        index = closeIndex + 1
                        continue
                    }
                }
            }
            
            // No markdown found, add the character as-is
            result.append(AttributedString(String(chars[index])))
            index += 1
        }
        
        self = result
    }
    
    /// Find the closing marker for a given markdown pattern
    private static func findClosingMarker(in chars: [Character], from startIndex: Int, marker: String) -> Int? {
        let markerLength = marker.count
        var i = startIndex
        
        // Quick scan for the first character of the marker
        while i + markerLength <= chars.count {
            // Quick check: if first char doesn't match, skip ahead
            if chars[i] != "*" {
                i += 1
                continue
            }
            
            // Check if we found the closing marker
            var matches = true
            for j in 0..<markerLength {
                if i + j >= chars.count || chars[i + j] != "*" {
                    matches = false
                    break
                }
            }
            
            if matches {
                // Make sure there's content before the closing marker
                if i > startIndex {
                    // For single *, make sure it's not part of ** or ***
                    if markerLength == 1 {
                        if i + 1 < chars.count && chars[i + 1] == "*" {
                            i += 1
                            continue
                        }
                    }
                    // For **, make sure it's not part of ***
                    else if markerLength == 2 {
                        if i + 2 < chars.count && chars[i + 2] == "*" {
                            i += 1
                            continue
                        }
                        if i > 0 && chars[i - 1] == "*" {
                            i += 1
                            continue
                        }
                    }
                    return i
                }
            }
            i += 1
        }
        
        return nil
    }
} 
