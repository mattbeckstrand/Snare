import SwiftUI
import MusicKit

struct AppleMusicTestView: View {
    @StateObject private var viewModel = AppleMusicTestViewModel()
    
    var body: some View {
        NavigationView {
            List {
                Section("Authorization Status") {
                    Text("Status: \(viewModel.authorizationStatus)")
                }
                
                if viewModel.isAuthorized {
                    Section("Recently Played") {
                        if viewModel.isLoading {
                            ProgressView()
                        } else if let error = viewModel.error {
                            Text("Error: \(error)")
                                .foregroundColor(.red)
                        } else {
                            ForEach(viewModel.recentlyPlayed, id: \.id) { song in
                                VStack(alignment: .leading) {
                                    Text(song.title)
                                        .font(.headline)
                                    Text(song.artist)
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                    
                    Section {
                        Button("Refresh") {
                            Task {
                                await viewModel.refreshContent()
                            }
                        }
                    }
                } else {
                    Section {
                        Button("Connect Apple Music") {
                            Task {
                                await viewModel.requestAuthorization()
                            }
                        }
                    }
                }
            }
            .navigationTitle("Apple Music Test")
            .task {
                await viewModel.checkAuthorization()
            }
        }
    }
}

@MainActor
class AppleMusicTestViewModel: ObservableObject {
    @Published var authorizationStatus: String = "Checking..."
    @Published var isAuthorized = false
    @Published var recentlyPlayed: [Song] = []
    @Published var isLoading = false
    @Published var error: String?
    
    private let appleMusicService = AppleMusicService.shared
    
    func checkAuthorization() async {
        isAuthorized = await appleMusicService.authService.isAuthorized()
        authorizationStatus = isAuthorized ? "Authorized" : "Not Authorized"
        
        if isAuthorized {
            await refreshContent()
        }
    }
    
    func requestAuthorization() async {
        do {
            try await appleMusicService.authService.requestAuthorization()
            let status = await appleMusicService.authService.getCurrentAuthStatus()
            isAuthorized = status == .authorized
            authorizationStatus = isAuthorized ? "Authorized" : "Not Authorized"
            if isAuthorized {
                await refreshContent()
            }
        } catch {
            self.error = error.localizedDescription
            isAuthorized = false
            authorizationStatus = "Not Authorized"
        }
    }
    
    func refreshContent() async {
        isLoading = true
        error = nil
        
        do {
            recentlyPlayed = try await appleMusicService.getRecentlyPlayed(limit: 10)
        } catch {
            self.error = error.localizedDescription
        }
        
        isLoading = false
    }
} 