import SwiftUI

struct NewReleasesSheet: View {
    let preloadedAlbums: [Album]
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm = NewReleasesViewModel()

    private var grid: [GridItem] {
        let cols = UIDevice.current.userInterfaceIdiom == .pad ? 6 : 3
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: cols)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: grid, spacing: 16) {
                    // Show actual albums
                    ForEach(vm.albums) { album in
                        NavigationLink(value: album) {
                            AlbumCoverCard(album: album)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .onAppear { vm.itemAppeared(album) }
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
            .navigationTitle("New Releases")
            .navigationBarTitleDisplayMode(.inline)
            .background(AppColors.background)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .task { await vm.loadFirstPage(preloadedAlbums: preloadedAlbums) }
        }
        .presentationDetents([.large])
        .background(AppColors.background)
    }
}

struct NewReleasesSheet_Previews: PreviewProvider {
    static var previews: some View {
        NewReleasesSheet(preloadedAlbums: [])
    }
}