import SwiftUI

struct PlatformlessOnboardingView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedPlatform: String? = nil
    
    var body: some View {
        ZStack {
            Color(.systemGroupedBackground)
                .ignoresSafeArea()
            
            VStack(spacing: 30) {
                Image(systemName: "music.note.house")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 60, height: 60)
                    .foregroundColor(.accentColor)
                
                VStack(spacing: 16) {
                    Text("Other Integrations Coming Soon")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                        .multilineTextAlignment(.center)
                    
                    Text("Create your profile now to review music and explore the app. For the best experience, consider connecting with Apple Music.")
                        .appTextStyle(.body)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                
                // Platform Preference Buttons
                VStack(spacing: 12) {
                    platformButton(name: "Spotify", platformKey: "spotify")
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
                        .background(Color.accentColor)
                        .cornerRadius(10)
                }
                .padding(.horizontal, 30)
                
                Button(action: {
                    authViewModel.authState = .onboardingPlatform
                }) {
                    Text("Back to Music Selection")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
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
                        .foregroundColor(.accentColor)
                }
            }
            .padding()
            .foregroundColor(.primary)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(selectedPlatform == platformKey ? Color.accentColor.opacity(0.2) : Color(.secondarySystemGroupedBackground))
            )
        }
    }
}

#Preview {
    PlatformlessOnboardingView()
        .environmentObject(AuthViewModel())
}