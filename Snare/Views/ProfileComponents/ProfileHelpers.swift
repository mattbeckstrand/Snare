import SwiftUI

// MARK: - Profile Helpers (extracted from ProfileView)

extension ProfileView {

    func getConnectedPlatforms() -> [String] {
        var platforms: [String] = []

        for connection in viewModel.platformConnections {
            if connection.isActive {
                if let platform = connection.platform {
                    platforms.append(platform.name)
                } else {
                    if connection.platformId.uuidString == "b715612c-4085-45a6-9894-83c77448d6e5" {
                        platforms.append("Spotify")
                    } else if connection.platformId.uuidString == "245d86e8-4d9a-4e6b-8c6c-551b3830f4af" {
                        platforms.append("Apple Music")
                    }
                }
            }
        }

        return platforms
    }

    @ViewBuilder
    func platformLogo(for platform: String) -> some View {
        switch platform.lowercased() {
        case "apple music":
            Image(systemName: "applelogo")
                .appTextStyle(.body)
                .foregroundColor(.primary)
        case "spotify":
            Image(systemName: "dot.radiowaves.left.and.right")
                .appTextStyle(.body)
                .foregroundColor(.green)
        default:
            HStack(spacing: 4) {
                Image(systemName: "music.note")
                    .appTextStyle(.body)
                    .foregroundColor(.gray)
                Text(platform)
                    .appTextStyle(.secondary)
                    .foregroundColor(.gray)
            }
        }
    }

    // Helper: rolling 30-day listens count
    var rollingListensCount: Int {
        return viewModel.totalListeningHistoryCount
    }

    // Helper: reviews count
    var reviewsCount: Int {
        let live = viewModel.userFavorites.count
        return live > 0 ? live : viewModel.cachedReviewCount
    }

    // Helper: tab number with caching
    func tabNumber(for tab: ProfileTab) -> String {
        if let cached = cachedTabNumbers[tab] {
            return cached
        }

        let number = calculateTabNumber(for: tab)

        struct __ProfileTabLogCache { static var last: [String: String] = [:] }
        if __ProfileTabLogCache.last[tab.rawValue] != number {
            let hasCachedData = (viewModel.user != nil) || !viewModel.listeningHistory.isEmpty || viewModel.totalListeningHistoryCount > 0 || viewModel.cachedReviewCount > 0 || viewModel.replyCount > 0
            let playlistsCount = UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds")?.count ?? viewModel.playlists.count
            print("[ProfileView] tabNumber tab=\(tab.rawValue) value=\(number) hasCachedData=\(hasCachedData) listensTotal=\(viewModel.totalListeningHistoryCount) historyItems=\(viewModel.listeningHistory.count) reviewsLive=\(viewModel.userFavorites.count) reviewsCached=\(viewModel.cachedReviewCount) replies=\(viewModel.replyCount) playlists=\(playlistsCount)")
            __ProfileTabLogCache.last[tab.rawValue] = number
        }
        cachedTabNumbers[tab] = number
        return number
    }

    func calculateTabNumber(for tab: ProfileTab) -> String {
        let summary = getCachedProfileSummary()
        switch tab {
        case .listens:
            let hasAccess = FeatureFlags.enableProfileSummary || viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }

            if !hasAccess {
                return "0"
            }

            if let s = summary, s.listens > 0 {
                return "\(s.listens)"
            } else if FeatureFlags.enableProfileSummary, viewModel.summaryListensCount > 0 {
                return "\(viewModel.summaryListensCount)"
            } else if viewModel.totalListeningHistoryCount > 0 {
                return "\(viewModel.totalListeningHistoryCount)"
            } else if !viewModel.listeningHistory.isEmpty {
                return "\(viewModel.listeningHistory.count)"
            } else {
                return "0"
            }

        case .reviews:
            if let s = summary, s.reviews > 0 {
                return "\(s.reviews)"
            } else if FeatureFlags.enableProfileSummary, viewModel.summaryReviewsCount > 0 {
                return "\(viewModel.summaryReviewsCount)"
            } else {
                return "\(max(reviewsCount, 0))"
            }

        case .playlists:
            let hasAccess = FeatureFlags.enableProfileSummary || viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }

            if !hasAccess {
                return "0"
            }

            if let s = summary, s.playlists > 0 {
                return "\(s.playlists)"
            } else if FeatureFlags.enableProfileSummary, viewModel.summaryPlaylistsCount > 0 {
                return "\(viewModel.summaryPlaylistsCount)"
            } else {
                let selectedPlaylistIds = Set(UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds") ?? [])
                return "\(selectedPlaylistIds.count)"
            }

        case .replies:
            if let s = summary, s.replies > 0 {
                return "\(s.replies)"
            } else if FeatureFlags.enableProfileSummary, viewModel.summaryRepliesCount > 0 {
                return "\(viewModel.summaryRepliesCount)"
            } else {
                return "\(max(viewModel.replyCount, 0))"
            }
        }
    }
}
