import SwiftUI

struct PopularAlbumsSheet: View {
    let preloadedAlbums: [PopularAlbum]
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm = PopularAlbumsViewModel()

    private var grid: [GridItem] {
        let cols = UIDevice.current.userInterfaceIdiom == .pad ? 4 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: cols)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: grid, spacing: 16) {
                    // Show actual albums
                    ForEach(vm.albums) { pa in
                        NavigationLink(value: pa.album) {
                            AlbumCoverCard(album: pa.album)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .onAppear { vm.itemAppeared(pa) }
                    }
                    
                    // Show skeleton placeholders if loading more
                    if vm.isLoadingMore {
                        ForEach(0..<8, id: \.self) { _ in
                            AlbumSkeletonCard()
                        }
                    }
                }
                .padding()
            }
            .navigationDestination(for: Album.self) { album in
                AlbumDetailView(album: album)
            }
            .navigationTitle("Popular Albums")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .task { await vm.loadFirstPage(preloadedAlbums: preloadedAlbums) }
        }
        .presentationDetents([.large])
    }
}

struct PopularAlbumsSheet_Previews: PreviewProvider {
    static var previews: some View {
        PopularAlbumsSheet(preloadedAlbums: [])
    }
}
