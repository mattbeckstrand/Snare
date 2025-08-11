import SwiftUI

struct PlatformlessOnboardingView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedPlatform: String? = nil
    
    var body: some View {
        ZStack {
            LinearGradient(gradient: Gradient(colors: [Color.gray.opacity(0.8), Color.blue.opacity(0.8)]),
                          startPoint: .top,
                          endPoint: .bottom)
                .ignoresSafeArea()
            
            VStack(spacing: 30) {
                Image(systemName: "music.note.house")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 60, height: 60)
                    .foregroundColor(.white)
                
                VStack(spacing: 16) {
                    Text("Other Integrations Coming Soon")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                    
                    Text("Create your profile now to review music and explore the app. For the best experience, consider connecting with Apple Music.")
                        .appTextStyle(.body)
                        .foregroundColor(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                
                // Platform Preference Buttons
                VStack(spacing: 12) {
                    platformButton(name: "Spotify", platformKey: "spotify")
                    platformButton(name: "Apple Music", platformKey: "apple_music")
                    platformButton(name: "YouTube Music", platformKey: "youtube_music")
                }
                .padding(.horizontal, 30)
                
                Button(action: {
                    authViewModel.continueAsPlatformlessUser(preferredPlatform: selectedPlatform)
                }) {
                    Text("Create Profile")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .cornerRadius(10)
                }
                .padding(.horizontal, 30)
                
                Button(action: {
                    authViewModel.authState = .onboardingPlatform
                }) {
                    Text("Back to Music Selection")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.8))
                }
                .padding(.top, 8)
                
                Spacer()
            }
            .padding(.top, 60)
        }
    }
    
    @ViewBuilder
    private func platformButton(name: String, platformKey: String) -> some View {
        Button(action: {
            if selectedPlatform == platformKey {
                selectedPlatform = nil // Deselect if tapped again
            } else {
                selectedPlatform = platformKey
            }
        }) {
            HStack {
                Text(name)
                    .font(.headline)
                Spacer()
                if selectedPlatform == platformKey {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.white)
                }
            }
            .padding()
            .foregroundColor(.white)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(selectedPlatform == platformKey ? Color.blue.opacity(0.8) : Color.white.opacity(0.2))
            )
        }
    }
}

#Preview {
    PlatformlessOnboardingView()
        .environmentObject(AuthViewModel())
}