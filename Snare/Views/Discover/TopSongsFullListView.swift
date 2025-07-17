import SwiftUI

struct TopSongsFullListView: View {
    let songs: [PopularSongDaily]
    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        NavigationView {
            List {
                ForEach(Array(songs.enumerated()), id: \.element.song.id) { index, item in
                    TopSongRowView(song: item.song, listenCount: item.metricCount, rank: index + 1)
                }
            }
            .navigationTitle("Top Songs This Week")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
    }
}

struct TopSongsFullListView_Previews: PreviewProvider {
    static var previews: some View {
        TopSongsFullListView(songs: [])
    }
} 