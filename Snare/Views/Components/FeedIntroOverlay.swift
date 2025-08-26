import SwiftUI

/// A floating card that introduces the user to their Home feed.
struct FeedIntroOverlay: View {
    var onNext: () -> Void
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("Welcome to the Home Feed!")
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                    .multilineTextAlignment(.leading)

                Text("Follow friends or make a review to get rid of Snare team dummy data.")
                    .font(.body)
                    .foregroundColor(.white.opacity(0.9))
                    .multilineTextAlignment(.leading)
            }
            
            Spacer()
            
            VStack {
                Button(action: onNext) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.25))
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(PlainButtonStyle())
                .accessibilityLabel("Next")
                .accessibilityAddTraits(.isButton)
                
                Spacer()
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.blue)
                .shadow(color: .black.opacity(0.2), radius: 10, x: 0, y: 5)
        )
        .padding(.horizontal, 16)
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
    }
}

/// A floating card that introduces the user to the avatar carousel.
struct CarouselIntroOverlay: View {
    var onNext: () -> Void
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("Friends' Music")
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                    .multilineTextAlignment(.leading)

                Text("Tap on friend avatars above to see what they've been listening to.")
                    .font(.body)
                    .foregroundColor(.white.opacity(0.9))
                    .multilineTextAlignment(.leading)
            }
            
            Spacer()
            
            VStack {
                Button(action: onNext) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.25))
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(PlainButtonStyle())
                .accessibilityLabel("Next")
                .accessibilityAddTraits(.isButton)
                
                Spacer()
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.blue)
                .shadow(color: .black.opacity(0.2), radius: 10, x: 0, y: 5)
        )
        .padding(.horizontal, 16)
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
    }
}

struct FeedIntroOverlay_Previews: PreviewProvider {
    static var previews: some View {
        ZStack {
            Color.gray.opacity(0.1).ignoresSafeArea()
            VStack(spacing: 20) {
                FeedIntroOverlay(onNext: {})
                CarouselIntroOverlay(onNext: {})
            }
        }
    }
}
