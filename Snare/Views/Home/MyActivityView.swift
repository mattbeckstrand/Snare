import SwiftUI

enum ProfileTab {
    case history, favorites, reviews
}

struct MyActivityView: View {
    @ObservedObject private var profileViewModel = ProfileViewModel.shared
    @State private var selectedTab: ProfileTab = .history
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        VStack {
            HStack {
                Button(action: { presentationMode.wrappedValue.dismiss() }) {
                    Image(systemName: "chevron.left")
                        .font(.title2)
                }
                Spacer()
                Text("My Activity")
                    .font(.headline)
                Spacer()
            }
            .padding()
            
            if profileViewModel.isLoading {
                LoadingView()
            } else if let errorMessage = profileViewModel.errorMessage {
                Text(errorMessage)
            } else {
                List(profileViewModel.listeningHistory) { item in
                    if let song = item.song {
                        SongRow(song: song, timestamp: item.timestamp, source: item.source)
                    }
                }
            }
        }
        .onAppear {
            Task {
                await profileViewModel.fetchData()
            }
        }
        .navigationBarHidden(true)
    }
} 