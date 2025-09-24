import Foundation

@MainActor
final class ArtistArtworkService {
    static let shared = ArtistArtworkService()
    private init() {}

    /// Legacy shim: returns a URL string for an artist image using the centralized ArtworkService
    func getArtworkUrl(for artistName: String) async -> String {
        if let url = await ArtworkService.shared.resolveArtistArtworkURL(artistName: artistName) {
            return url.absoluteString
        }
        return ""
    }
}


