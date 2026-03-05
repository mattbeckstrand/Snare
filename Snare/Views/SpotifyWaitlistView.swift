import SwiftUI

struct SpotifyWaitlistView: View {
    @ObservedObject var authViewModel: MusicPlatformAuthViewModel
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                // Header
                VStack(spacing: 16) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 60))
                        .foregroundColor(.green)
                    
                    Text("Spotify Waitlist")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                    
                    Text("Join the queue for full Spotify integration")
                        .font(.title2)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 40)
                
                // Explanation
                VStack(alignment: .leading, spacing: 16) {
                    ExplanationRow(
                        icon: "person.2.fill",
                        title: "Limited Beta",
                        description: "Due to Spotify's requirements, we can only have 25 users with full access until we reach 250,000 total users."
                    )
                    
                    ExplanationRow(
                        icon: "checkmark.circle.fill",
                        title: "What You Get",
                        description: "Join now to write reviews, see your friends' activity, and be first in line when full access opens up."
                    )
                    
                    ExplanationRow(
                        icon: "clock.fill",
                        title: "Coming Soon",
                        description: "Automatic listening history sync will be available once we hit our user milestone."
                    )
                }
                .padding(.horizontal, 20)
                
                Spacer()
                
                // Action Buttons
                VStack(spacing: 12) {
                    Button(action: {
                        authViewModel.joinSpotifyWaitlist()
                    }) {
                        HStack {
                            if authViewModel.isLoading {
                                ProgressView()
                                    .scaleEffect(0.8)
                                    .tint(.white)
                            } else {
                                Image(systemName: "person.badge.plus")
                            }
                            Text("Join Waitlist")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color.green)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    .disabled(authViewModel.isLoading)
                    
                    Button("Maybe Later") {
                        dismiss()
                    }
                    .foregroundColor(.secondary)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
                
                if let error = authViewModel.error {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.caption)
                        .padding(.horizontal, 20)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") {
                        dismiss()
                    }
                }
            }
        }
    }
}

struct ExplanationRow: View {
    let icon: String
    let title: String
    let description: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(.green)
                .frame(width: 24)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .fontWeight(.semibold)
                
                Text(description)
                    .font(.body)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

#Preview {
    SpotifyWaitlistView(authViewModel: MusicPlatformAuthViewModel.shared)
} 