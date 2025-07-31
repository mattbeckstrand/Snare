import SwiftUI

import UIKit

struct OnboardingLoadingView: View {
    @State private var rotationAngle: Double = 0
    @State private var animationSpeed: Double = 4.0 // start slow (seconds per rotation)
    @State private var showLogo = true
    @State private var showWelcome = false
    @State private var welcomeScale: CGFloat = 0.6
    @State private var welcomeOpacity: Double = 0

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()

            VStack(spacing: 24) {
                if showLogo {
                    // Spinning logo inside white circle
                    ZStack {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 110, height: 110)
                            .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 2)

                        Image("logo_bw")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 80, height: 80)
                            .rotationEffect(.degrees(rotationAngle))
                            .blur(radius: animationSpeed < 0.2 ? 2 : 0)
                    }
                    .onAppear { startAcceleratingAnimation() }
                }

                if showWelcome {
                    VStack(spacing: 12) {
                        Text("Welcome to Snare!")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .scaleEffect(welcomeScale)
                            .opacity(welcomeOpacity)
                            .onAppear {
                                withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) {
                                    welcomeScale = 1.0
                                    welcomeOpacity = 1.0
                                }
                            }

                        Text("Let's show you how to get the most out of your music experience")
                            .font(.body)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                            .opacity(welcomeOpacity)
                    }
                }
            }
        }
    }

    // MARK: - Animation
    private func startAcceleratingAnimation() {
        // Haptic generator
        let impactGen = UIImpactFeedbackGenerator(style: .light)
        impactGen.prepare()
        // base spin
        withAnimation(.linear(duration: animationSpeed).repeatForever(autoreverses: false)) {
            rotationAngle = 360
        }

        let steps = 20
        let totalDuration: Double = 2.0
        let stepDuration = totalDuration / Double(steps)

        for i in 1...steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + stepDuration * Double(i)) {
                let progress = Double(i) / Double(steps)
                let eased = pow(progress, 3.0) // cubic easing
                animationSpeed = 4.0 * pow(0.05, eased) // from 4s to ~0.02s

                // spin update
                withAnimation(.linear(duration: animationSpeed).repeatForever(autoreverses: false)) {
                    rotationAngle += 360
                }
                // haptic with increasing intensity
                let intensity = min(1.0, CGFloat(progress))
                impactGen.impactOccurred(intensity: intensity)

            }
        }

        // hide logo after spin completes
        DispatchQueue.main.asyncAfter(deadline: .now() + totalDuration + 0.2) {
            withAnimation(.easeOut(duration: 0.25)) {
                showLogo = false
            }
        }
        // show welcome after blank pause
        DispatchQueue.main.asyncAfter(deadline: .now() + totalDuration + 0.5) {
            showWelcome = true
        }
    }
}

#Preview {
    OnboardingLoadingView()
}