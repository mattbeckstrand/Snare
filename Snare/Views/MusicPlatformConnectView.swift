import SwiftUI
import Combine

struct MusicPlatformConnectView: View {
    @EnvironmentObject var viewModel: MusicPlatformAuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isSyncing = false
    @State private var syncResult: String?
    @State private var showError = false
    
    var body: some View {
        VStack(spacing: 32) {
            Text("Connect a Music Platform")
                .font(.largeTitle)
                .fontWeight(.bold)
                .padding(.top, 60)
            Text("To get started, connect your Spotify or Apple Music account.")
                .font(.title3)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Spacer()
            Button(action: {
                viewModel.connectSpotify()
            }) {
                HStack {
                    Image(systemName: "music.note")
                    Text("Connect Spotify")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.green.opacity(0.2))
                .foregroundColor(.green)
                .cornerRadius(12)
            }
            .padding(.horizontal)
            Button(action: {
                viewModel.connectAppleMusic()
            }) {
                HStack {
                    Image(systemName: "applelogo")
                    Text("Connect Apple Music")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.purple.opacity(0.2))
                .foregroundColor(.purple)
                .cornerRadius(12)
            }
            .padding(.horizontal)
            if let error = viewModel.error {
                Text(error)
                    .foregroundColor(.red)
                    .padding()
            }
            Spacer()
        }
    }
    
    private func syncSpotifyHistory() async {
        self.isSyncing = true
        self.syncResult = nil
        
        do {
            try await ListeningHistoryService.shared.syncSpotifyHistory()
            self.syncResult = "Successfully synced Spotify history"
        } catch {
            self.syncResult = "Error syncing Spotify history: \(error.localizedDescription)"
        }
        
        self.isSyncing = false
    }
    
    private func syncAppleMusicHistory() async {
        self.isSyncing = true
        self.syncResult = nil
        
        do {
            try await ListeningHistoryService.shared.syncAppleMusicHistory()
            self.syncResult = "Successfully synced Apple Music history"
        } catch {
            self.syncResult = "Error syncing Apple Music history: \(error.localizedDescription)"
        }
        
        self.isSyncing = false
    }
}

#Preview {
    MusicPlatformConnectView()
} 