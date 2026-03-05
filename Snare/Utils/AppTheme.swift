import SwiftUI
import UIKit

// MARK: - Global Typography & Color Tokens
// Central place for app-wide styling so we keep a single source of truth.
// Add more tokens (spacing, cornerRadius, etc.) as the design evolves.
struct AppTypography {
    /// Large title used for prominent headers (e.g., onboarding screens)
    static let largeTitle = Font.system(size: 34, weight: .bold, design: .rounded)
    /// Regular page title (e.g., screen headers)
    static let title = Font.system(size: 28, weight: .bold, design: .rounded)
    /// Section headers within a screen
    static let sectionTitle = Font.system(size: 20, weight: .semibold, design: .rounded)
    /// Primary body text
    static let body = Font.system(size: 16, weight: .regular, design: .rounded)
    /// Secondary text / meta information
    static let secondary = Font.system(size: 14, weight: .regular, design: .rounded)
    /// Tiny captions (e.g., badges, footnotes)
    static let caption = Font.system(size: 12, weight: .medium, design: .rounded)

    // --- New tokens for large/small extremes ---
    /// Very large hero numbers or call-outs
    static let display = Font.system(size: 48, weight: .bold, design: .rounded)
    /// Headlines used inside cards or list rows (between sectionTitle and body)
    static let headline = Font.system(size: 20, weight: .semibold, design: .rounded)
    /// Footnote—smaller than caption for dense tables or disclaimers
    static let footnote = Font.system(size: 11, weight: .medium, design: .rounded)

    /// Immersive card title (e.g., VerticalReviewCard)
    static let cardTitle = Font.system(size: 22, weight: .bold, design: .rounded)

    // --- Branded Logo Font ---
    /// Logo word-mark for the app header (serif contrast against rounded UI text)
    /// You can swap the font name here to instantly change the logo across the app.
    static let logo = Font.system(size: 32, weight: .bold, design: .serif)
}

struct AppColors {
    // Add custom color tokens if desired; for now we forward to system colors.
    static let primary = Color.primary
    static let secondary = Color.secondary
    static let accent = Color.blue
    // Global app background: dynamic. Gunmetal gray in dark mode, system background in light mode
    static let background: Color = {
        let uiColor = UIColor { trait in
            if trait.userInterfaceStyle == .dark {
                // Gunmetal: #1F262A (31,38,42)
                return UIColor(red: 31.0/255.0, green: 38.0/255.0, blue: 42.0/255.0, alpha: 1.0)
            } else {
                return UIColor.systemBackground
            }
        }
        return Color(uiColor)
    }()
}

// Convenience view modifier so we can write `.appFont(.body)`
extension View {
    func appFont(_ font: Font) -> some View {
        self.font(font)
    }
}

// MARK: - Semantic Text Style Enum
enum AppTextStyle {
    case largeTitle
    case title
    case sectionTitle
    case body
    case secondary
    case caption
    case display
    case headline
    case footnote
    case logo
    case cardTitle

    /// Map each style to its corresponding AppTypography font.
    /// - Returns: A SwiftUI Font representing the style.
    var font: Font {
        switch self {
        case .largeTitle:     return AppTypography.largeTitle
        case .title:          return AppTypography.title
        case .sectionTitle:   return AppTypography.sectionTitle
        case .body:           return AppTypography.body
        case .secondary:      return AppTypography.secondary
        case .caption:        return AppTypography.caption
        case .display:        return AppTypography.display
        case .headline:       return AppTypography.headline
        case .footnote:       return AppTypography.footnote
        case .logo:           return AppTypography.logo
        case .cardTitle:      return AppTypography.cardTitle
        }
    }
}

// MARK: - View helpers
extension View {
    /// Apply the app's typography style in a semantic way.
    /// Usage: `Text("Hello").appTextStyle(.body)`
    /// - Parameter style: One of the predefined AppTextStyle cases.
    /// - Returns: A view with the font applied.
    func appTextStyle(_ style: AppTextStyle) -> some View {
        self.font(style.font)
    }
    
    /// Convenience for setting a foreground color from `AppColors`.
    /// Example: `.appForeground(.accent)`
    func appForeground(_ color: Color) -> some View {
        self.foregroundColor(color)
    }
} 

// MARK: - Specialized modifiers for Text to keep chainable Text type
extension Text {
    /// Apply AppTypography via AppTextStyle while preserving Text type so we can concatenate with '+' operator.
    func appTextStyle(_ style: AppTextStyle) -> Text {
        self.font(style.font)
    }

    /// Convenience color setter that still returns Text.
    func appForeground(_ color: Color) -> Text {
        self.foregroundColor(color)
    }
}

// MARK: - Spacing (4pt base grid)
struct AppSpacing {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 32
}

// MARK: - Corner Radii
struct AppCornerRadius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
}

// MARK: - Shadows
struct AppShadow {
    static func card(for colorScheme: ColorScheme) -> (color: Color, radius: CGFloat, y: CGFloat) {
        colorScheme == .dark
            ? (Color.white.opacity(0.05), 4, 2)
            : (Color.black.opacity(0.08), 4, 2)
    }
}

// MARK: - Card Background
extension AppColors {
    static func cardBackground(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color(.tertiarySystemBackground) : Color(.systemBackground)
    }
}

// MARK: - Card Style Modifier
struct AppCardStyleModifier: ViewModifier {
    let colorScheme: ColorScheme
    let showBackground: Bool
    let showShadow: Bool

    func body(content: Content) -> some View {
        let shadow = AppShadow.card(for: colorScheme)
        content
            .background(showBackground ? AppColors.cardBackground(for: colorScheme) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: showBackground ? AppCornerRadius.lg : 0, style: .continuous))
            .shadow(
                color: showShadow ? shadow.color : .clear,
                radius: showShadow ? shadow.radius : 0,
                x: 0,
                y: showShadow ? shadow.y : 0
            )
    }
}

extension View {
    func appCardStyle(colorScheme: ColorScheme, showBackground: Bool = true, showShadow: Bool = true) -> some View {
        modifier(AppCardStyleModifier(colorScheme: colorScheme, showBackground: showBackground, showShadow: showShadow))
    }
}