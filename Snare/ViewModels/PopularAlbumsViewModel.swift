import Foundation
import SwiftUI

@MainActor
final class PopularAlbumsViewModel: ObservableObject {
    @Published private(set) var albums: [PopularAlbum] = []
    @Published private(set) var isLoadingMore: Bool = false
    @Published private(set) var hasMore: Bool = true

    private var currentOffset: Int = 0
    private let pageSize: Int = 50

    func loadFirstPage(preloadedAlbums: [PopularAlbum] = []) async {
        albums = preloadedAlbums
        currentOffset = preloadedAlbums.count
        hasMore = true
        
        // If we have preloaded albums, load the next page to fill out the grid
        if !preloadedAlbums.isEmpty {
            await loadNextPage()
        } else {
            await loadNextPage()
        }
    }

    func loadNextPage() async {
        guard !isLoadingMore, hasMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let fetched = try await DiscoveryService.shared.fetchPopularAlbums(limit: pageSize, offset: currentOffset)
            if fetched.isEmpty {
                hasMore = false
                return
            }
            let wrapped = fetched.map { album in
                PopularAlbum(album: album, listenCount: 0, uniqueListeners: 0, averageRating: 0, reviewCount: 0)
            }
            albums.append(contentsOf: wrapped)
            currentOffset += pageSize
            hasMore = fetched.count == pageSize
        } catch {
            print("❌ Failed to fetch popular albums page: \(error)")
            hasMore = false
        }
    }

    // Called by the grid when an item appears
    func itemAppeared(_ album: PopularAlbum) {
        guard let last = albums.last else { return }
        if album.id == last.id {
            Task { await loadNextPage() }
        }
    }
}
