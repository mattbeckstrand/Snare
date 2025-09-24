import Foundation
import Kingfisher

/// Configure Kingfisher cache and downloader for better first-screen performance.
@MainActor
final class ImageCacheTuner {
    static let shared = ImageCacheTuner()
    private init() {}
    private var inFlightCount: Int = 0
    private var totalDownloadedBytes: Int = 0
    private var totalCompletedDownloads: Int = 0

    func configure() {
        let cache = KingfisherManager.shared.cache
        // Keep more avatars/artwork hot while avoiding churn.
        cache.memoryStorage.config.totalCostLimit = 60 * 1024 * 1024 // 60 MB
        cache.memoryStorage.config.countLimit = 600
        cache.diskStorage.config.sizeLimit = 300 * 1024 * 1024 // 300 MB
        cache.diskStorage.config.expiration = .days(30)

        let downloader = KingfisherManager.shared.downloader
        // Limit concurrency to reduce head-of-line blocking on first screen.
        downloader.downloadTimeout = 20
        downloader.sessionConfiguration.httpMaximumConnectionsPerHost = 6

        // Lightweight monitoring of in-flight downloads and payload sizes (DEBUG only)
        #if DEBUG
        downloader.delegate = self
        #endif
    }
}

#if DEBUG
extension ImageCacheTuner: ImageDownloaderDelegate {
    func imageDownloader(_ downloader: Kingfisher.ImageDownloader, willDownloadImageForURL url: URL, with request: URLRequest?) {
        inFlightCount += 1
        let host = url.host ?? "(unknown)"
        print("PERF Downloader willDownload: url=\(url.absoluteString) host=\(host) in_flight=\(inFlightCount)")
    }
    func imageDownloader(_ downloader: Kingfisher.ImageDownloader, didDownload data: Data, for url: URL, with response: URLResponse?) {
        let kb = Double(data.count) / 1024.0
        inFlightCount = max(0, inFlightCount - 1)
        totalDownloadedBytes += data.count
        totalCompletedDownloads += 1
        let avgKB = totalCompletedDownloads > 0 ? (Double(totalDownloadedBytes) / 1024.0) / Double(totalCompletedDownloads) : 0
        let host = url.host ?? "(unknown)"
        print(String(format: "PERF Downloader didDownload: %@ host=%@ (%.1f KB) in_flight=%d avg_payload=%.1f KB", url.absoluteString, host, kb, inFlightCount, avgKB))
    }
}
#endif


