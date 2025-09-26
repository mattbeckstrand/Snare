import SwiftUI

// Test view to validate onboarding components work correctly
struct OnboardingTestView: View {
    @StateObject private var onboardingState = OnboardingState.shared
    @State private var showChat = false
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Onboarding Test")
                .font(.title)
            
            VStack(alignment: .leading, spacing: 8) {
                Text("Current Step: \(onboardingState.currentStep.rawValue)")
                Text("Progress: \(Int(onboardingState.progress * 100))%")
                Text("Is Active: \(onboardingState.isActive)")
                Text("Is Complete: \(onboardingState.isOnboardingComplete)")
            }
            .padding()
            .background(Color.gray.opacity(0.1))
            .cornerRadius(8)
            
            VStack(spacing: 12) {
                Button("Start Onboarding") {
                    onboardingState.startOnboarding()
                }
                
                Button("Show Chat") {
                    showChat = true
                }
                
                Button("Complete Onboarding") {
                    onboardingState.completeOnboarding()
                }
                
                Button("Reset Onboarding") {
                    UserDefaults.standard.removeObject(forKey: "hasCompletedOnboarding")
                    UserDefaults.standard.removeObject(forKey: "onboarding_completed_steps")
                    UserDefaults.standard.removeObject(forKey: "onboarding_current_step")
                    UserDefaults.standard.removeObject(forKey: "onboarding_is_active")
                    
                    // Recreate the onboarding state
                    onboardingState.startOnboarding()
                }
            }
        }
        .padding()
        .fullScreenCover(isPresented: $showChat) {
            ChatView(isOnboarding: true)
        }
    }
}

#Preview {
    OnboardingTestView()
}