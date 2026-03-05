import SwiftUI

// MARK: - Animation Presets

extension Animation {
    /// Tap scale bounce on buttons/cards
    static let snareButtonPress = Animation.spring(response: 0.3, dampingFraction: 0.6)

    /// Press-in on scenario/interactive cards
    static let snareCardPress = Animation.spring(response: 0.4, dampingFraction: 0.8)

    /// Like/repost/toggle icon changes
    static let snareMicroInteraction = Animation.easeInOut(duration: 0.1)

    /// Follow button scale, like button scale
    static let snareLikeToggle = Animation.easeInOut(duration: 0.15)

    /// Tab switches, form validation, loading
    static let snareStateChange = Animation.easeInOut(duration: 0.2)

    /// Navigation-level transitions, scroll
    static let snareNavigation = Animation.easeInOut(duration: 0.3)

    /// Toast/overlay appearance
    static let snareToastIn = Animation.spring(response: 0.35, dampingFraction: 0.88)

    /// Toast dismiss
    static let snareToastOut = Animation.easeInOut(duration: 0.25)

    /// Swipe-to-go-back gesture
    static let snareSwipeDismiss = Animation.interactiveSpring(response: 0.35, dampingFraction: 0.86, blendDuration: 0.25)

    /// Swipe-to-dismiss completion (view exits screen — faster, less bounce)
    static let snareSwipeDismissComplete = Animation.interactiveSpring(response: 0.28, dampingFraction: 0.92, blendDuration: 0.1)

    /// Feed card delete burst
    static let snareDeleteCollapse = Animation.spring(response: 0.4, dampingFraction: 0.7)

    /// Review delete confirmation
    static let snareDeleteConfirm = Animation.spring(response: 0.3, dampingFraction: 0.8)

    /// Loading indicator pulse
    static let snareLoadingPulse = Animation.easeInOut(duration: 0.3).repeatForever(autoreverses: true)

    /// Content appearing after load completes
    static let snareContentAppear = Animation.easeOut(duration: 0.25)

    /// Onboarding step transitions
    static let snareOnboardingTransition = Animation.spring(response: 0.45, dampingFraction: 0.85)

    /// Hero/shared-element transitions
    static let snareHeroTransition = Animation.spring(response: 0.4, dampingFraction: 0.82)
}

// MARK: - Transition Presets

extension AnyTransition {
    /// Loading/refresh indicators
    static let snareFade = AnyTransition.opacity

    /// Like count badges
    static let snareBadge = AnyTransition.scale.combined(with: .opacity)

    /// Tab number text, hint bubbles
    static let snareHintOverlay = AnyTransition.opacity.combined(with: .scale(scale: 0.9))

    /// Feed intro overlay cards
    static let snareIntroCard = AnyTransition.opacity.combined(with: .scale(scale: 0.95))

    /// Profile tab content, underline
    static let snareTabContent = AnyTransition.opacity.combined(with: .move(edge: .leading))

    /// Mention suggestions, dropdown lists
    static let snareDropdown = AnyTransition.opacity.combined(with: .move(edge: .top))

    /// Toasts, FAB, now-playing bar
    static let snareToast = AnyTransition.move(edge: .bottom).combined(with: .opacity)

    /// Notification banners
    static let snareNotificationBanner = AnyTransition.asymmetric(
        insertion: .opacity.combined(with: .move(edge: .top)),
        removal: .opacity.combined(with: .move(edge: .top))
    )

    /// Onboarding forward (left-to-right progression)
    static let snareOnboardingForward = AnyTransition.asymmetric(
        insertion: .move(edge: .trailing).combined(with: .opacity),
        removal: .move(edge: .leading).combined(with: .opacity)
    )

    /// Onboarding backward
    static let snareOnboardingBackward = AnyTransition.asymmetric(
        insertion: .move(edge: .leading).combined(with: .opacity),
        removal: .move(edge: .trailing).combined(with: .opacity)
    )
}
