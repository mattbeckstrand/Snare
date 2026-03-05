import SwiftUI

/// Horizontal dots indicator showing onboarding progress.
struct OnboardingProgressDots: View {
    let currentStep: Int
    let totalSteps: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(1...totalSteps, id: \.self) { step in
                Circle()
                    .fill(step <= currentStep ? Color.accentColor : Color.gray.opacity(0.4))
                    .frame(width: step == currentStep ? 10 : 8,
                           height: step == currentStep ? 10 : 8)
                    .animation(.snareStateChange, value: currentStep)
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 4)
    }
}
