import SwiftUI
import UIKit

struct WelcomeSlidesView: View {
    let onComplete: () -> Void
    @State private var currentSlide = 0
    @State private var showCommunityGuidelines = false
    @Environment(\.colorScheme) private var colorScheme

    // Intro animation state (slide 0)
    @State private var showLogo = true
    @State private var rotationAngle: Double = 0
    @State private var animationSpeed: Double = 4.0 // seconds per rotation
    @State private var introContentScale: CGFloat = 0.6
    @State private var introContentOpacity: Double = 0

    private let slides: [SlideContent] = [
        SlideContent(
            icon: "sparkles",
            title: "Welcome to Snare!",
            subtitle: "Discover Together",
            description: "Find new music through friends you trust and share your own taste."
        ),
        SlideContent(
            icon: "star.fill",
            title: "Share Your Take",
            subtitle: "Review tracks you love (or hate)",
            description: "Your opinions help friends explore and build their taste profiles."
        ),
        SlideContent(
            icon: "music.note.list",
            title: "Build Your Taste Profile",
            subtitle: "Show your musical identity",
            description: "Your profile grows with every review and discovery you post."
        ),
        SlideContent(
            icon: "heart.fill",
            title: "Community Guidelines",
            subtitle: "Keep Snare welcoming for everyone",
            description: "We're committed to creating a respectful community. Please review our guidelines to help keep Snare a positive space for music lovers."
        )
    ]

    var body: some View {
        ZStack {
            MonochromeBackground()

            VStack {
                // Skip button
                HStack {
                    Spacer()
                    Button("Skip") { onComplete() }
                        .foregroundColor(.white.opacity(0.7))
                        .padding()
                }
                Spacer()

                TabView(selection: $currentSlide) {
                    firstSlideView().tag(0)
                    ForEach(1..<slides.count, id: \.self) { index in
                        slideView(for: slides[index]).tag(index)
                    }
                }
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))

                Spacer()

                // Progress dots
                HStack(spacing: 8) {
                    ForEach(0..<slides.count, id: \.self) { i in
                        Circle()
                            .fill(i == currentSlide ? Color.white : Color.white.opacity(0.35))
                            .frame(width: 8, height: 8)
                    }
                }
                .padding(.bottom, 24)

                // Next / Get Started button
                Button(action: nextTapped) {
                    Text(currentSlide == slides.count - 1 ? "Get Started" : "Next")
                        .fontWeight(.bold)
                        .foregroundColor(colorScheme == .light ? .white : .black)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(colorScheme == .light ? Color.black : Color.white)
                        .cornerRadius(16)
                }
                .padding(.horizontal, 30)
                .padding(.bottom, 10)
                
                // Community Guidelines link on last slide
                if currentSlide == slides.count - 1 {
                    Button("View Community Guidelines") {
                        showCommunityGuidelines = true
                    }
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .padding(.bottom, 20)
                }
            }
        }
        .sheet(isPresented: $showCommunityGuidelines) {
            CommunityGuidelinesView()
        }
    }

    private func nextTapped() {
        if currentSlide < slides.count - 1 {
            withAnimation { currentSlide += 1 }
        } else {
            onComplete()
        }
    }

    // MARK: Slide 0 with intro animation
    private func firstSlideView() -> some View {
        VStack(spacing: 24) {
            if showLogo {
                ZStack {
                    Circle()
                        .fill(Color(.systemBackground))
                        .frame(width: 135, height: 135)
                        .shadow(color: Color.primary.opacity(0.15), radius: 8, x: 0, y: 2)
                    Image("logo_bw")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 90, height: 90)
                        .rotationEffect(.degrees(rotationAngle))
                        .blur(radius: animationSpeed < 0.2 ? 2 : 0)
                }
                .onAppear { startIntroAnimation() }
            } else {
                introContent
            }
        }
        .padding(.horizontal, 30)
    }

    private var introContent: some View {
        VStack(spacing: 12) {
            Text(slides[0].title)
                .font(.largeTitle)
                .fontWeight(.bold)
                .scaleEffect(introContentScale)
                .opacity(introContentOpacity)
            Text(slides[0].subtitle)
                .font(.title2)
                .fontWeight(.medium)
                .foregroundColor(.secondary)
                .opacity(introContentOpacity)
            Text(slides[0].description)
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
                .opacity(introContentOpacity)
        }
    }

    // MARK: Other slides
    private func slideView(for slide: SlideContent) -> some View {
        VStack(spacing: 24) {
            Image(systemName: slide.icon)
                .font(.system(size: 80))
                .foregroundColor(colorScheme == .light ? .black : .white)
                .symbolRenderingMode(.monochrome)
            VStack(spacing: 12) {
                Text(slide.title)
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .multilineTextAlignment(.center)
                Text(slide.subtitle)
                    .font(.title2)
                    .fontWeight(.medium)
                    .foregroundColor(colorScheme == .light ? .black.opacity(0.7) : .white.opacity(0.7))
                    .multilineTextAlignment(.center)
                Text(slide.description)
                    .font(.body)
                    .foregroundColor(colorScheme == .light ? .black.opacity(0.7) : .white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
            }
        }
        .padding(.horizontal, 30)
    }

    // MARK: Intro animation logic
    private func startIntroAnimation() {
        let impact = UIImpactFeedbackGenerator(style: .heavy)
        impact.prepare()

        // base spin
        withAnimation(.linear(duration: animationSpeed).repeatForever(autoreverses: false)) {
            rotationAngle = 360
        }
        // accelerate
        let steps = 20
        let total: Double = 2.0
        let stepDur = total / Double(steps)
        for i in 1...steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + stepDur * Double(i)) {
                let progress = Double(i) / Double(steps)
                let eased = pow(progress, 3.0)
                animationSpeed = 4.0 * pow(0.05, eased)
                withAnimation(.linear(duration: animationSpeed).repeatForever(autoreverses: false)) {
                    rotationAngle += 360
                }
                impact.impactOccurred(intensity: min(1.0, CGFloat(progress * 1.3)))
            }
        }
        // finish spin – hide logo & deliver final haptic hit
        DispatchQueue.main.asyncAfter(deadline: .now() + total + 0.2) {
            let finalBuzz = UIImpactFeedbackGenerator(style: .rigid)
            finalBuzz.prepare()
            finalBuzz.impactOccurred(intensity: 1.0) // stronger final buzz
            withAnimation(.easeOut(duration: 0.25)) {
                showLogo = false
            }
        }
        // blank gap (~0.8 s) before revealing text
        DispatchQueue.main.asyncAfter(deadline: .now() + total + 1.0) {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) {
                introContentScale = 1.0
                introContentOpacity = 1.0
            }
        }
    }
}

private struct SlideContent {
    let icon: String
    let title: String
    let subtitle: String
    let description: String
}

#Preview {
    WelcomeSlidesView(onComplete: {})
}
