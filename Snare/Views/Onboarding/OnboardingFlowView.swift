import SwiftUI

struct OnboardingFlowView: View {
    @StateObject private var onboardingState = OnboardingState.shared
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        Group {
            if onboardingState.isOnboardingComplete {
                // Navigate to main app
                EmptyView()
                    .onAppear {
                        dismiss()
                    }
            } else {
                ChatView(isOnboarding: true)
                    .environmentObject(onboardingState)
                    .onAppear {
                        if !onboardingState.isActive {
                            onboardingState.startOnboarding()
                        }
                    }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .onboardingCompleted)) { _ in
            dismiss()
        }
    }
}

struct OnboardingWelcomeView: View {
    @State private var showOnboardingFlow = false
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(
                colors: [Color.blue.opacity(0.8), Color.purple.opacity(0.8)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            VStack(spacing: 32) {
                Spacer()
                
                // Logo and title
                VStack(spacing: 16) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 80, weight: .light))
                        .foregroundColor(.white)
                    
                    Text("Welcome to Snare")
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                    
                    Text("Discover music through your friends")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                }
                
                Spacer()
                
                // CTA Button
                VStack(spacing: 16) {
                    Button(action: {
                        showOnboardingFlow = true
                    }) {
                        Text("Get Started")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.blue)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(Color.white)
                            )
                    }
                    
                    Button(action: {
                        // Skip onboarding
                        OnboardingState.shared.completeOnboarding()
                    }) {
                        Text("Skip for now")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white.opacity(0.8))
                    }
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 50)
            }
        }
        .fullScreenCover(isPresented: $showOnboardingFlow) {
            OnboardingFlowView()
                .environmentObject(authViewModel)
        }
    }
}

#Preview {
    OnboardingWelcomeView()
        .environmentObject(AuthViewModel())
}