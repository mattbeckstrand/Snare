import SwiftUI

// MARK: - Review Detail Actions (extracted from ReviewDetailView)

extension ReviewDetailView {

    func openAttachment(_ song: Song) async {
        await MainActor.run { isOpeningSongId = song.id }
        let result = await CrossPlatformLinkService.shared.getSongLink(for: song)
        if let url = result.url {
            await MainActor.run { UIApplication.shared.open(url) }
        }
        await MainActor.run { isOpeningSongId = nil }
    }

    func openAllAttachmentsInAppleMusic() async {
        guard !attachedSongs.isEmpty else { return }
        // Prefer Apple Music links when available; fall back to cross-platform for each
        for song in attachedSongs {
            if let id = song.appleMusicId, id.range(of: "^\\d{7,12}$", options: .regularExpression) != nil {
                if let region = Locale.current.region?.identifier.lowercased(),
                   let url = URL(string: "https://music.apple.com/\(region)/song/\(id)") {
                    await MainActor.run { UIApplication.shared.open(url) }
                    return
                }
            }
        }
        // If none have direct Apple IDs, open the first via cross-platform as a fallback
        if let first = attachedSongs.first {
            await openAttachment(first)
        }
    }

    func loadAttachments() async {
        // Applies to album and artist reviews; first try relational table, fallback to legacy JSONB
        guard favorite.itemType == "album" || favorite.itemType == "artist" else { return }
        // Prefer new relational attachments (retry once after small delay to account for eventual consistency)
        var relationalSongs = await reviewService.fetchAttachedSongsByReviewId(favorite.id)
        if relationalSongs.isEmpty {
            try? await Task.sleep(nanoseconds: 250_000_000) // 250ms
            relationalSongs = await reviewService.fetchAttachedSongsByReviewId(favorite.id)
        }
        if !relationalSongs.isEmpty { await MainActor.run { self.attachedSongs = relationalSongs }; return }
        // Legacy fallback: read from item_metadata.attachedSongIds
        guard let meta = favorite.itemMetadata,
              let data = meta.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let idStrings = json["attachedSongIds"] as? [String] else { return }
        let ids = idStrings.compactMap { UUID(uuidString: $0) }
        guard !ids.isEmpty else { return }
        do {
            let songs = try await SupabaseService.shared.fetchSongsByIdsOrdered(ids)
            await MainActor.run { self.attachedSongs = songs }
        } catch {
        }
    }

    func refreshFavorite() {
        Task {
            do {
                if let updated = try await reviewService.fetchReviewById(favorite.id) {
                    await MainActor.run { self.favorite = updated }
                    // Reload attachments in case metadata changed during edit
                    await loadAttachments()
                } else {
                    // Fallback: fetch by item identity
                    if favorite.itemType == "song", let song = favorite.toSong() {
                        if let currentUserId = AuthService.shared.session?.user.id.uuidString,
                           let latest = try await reviewService.fetchReviewsForSong(song, limit: 1).first(where: { $0.userId.lowercased() == currentUserId.lowercased() }) {
                            await MainActor.run { self.favorite = latest }
                            await loadAttachments()
                        }
                    } else if favorite.itemType == "album", let album = favorite.toAlbum() {
                        if let currentUserId = AuthService.shared.session?.user.id.uuidString,
                           let latest = try await reviewService.fetchReviewsForAlbum(album, limit: 1).first(where: { $0.userId.lowercased() == currentUserId.lowercased() }) {
                            await MainActor.run { self.favorite = latest }
                            await loadAttachments()
                        }
                    } else if favorite.itemType == "artist", let artistName = favorite.title {
                        if let currentUserId = AuthService.shared.session?.user.id.uuidString,
                           let latest = try await reviewService.fetchReviewsForArtist(artistName, limit: 1).first(where: { $0.userId.lowercased() == currentUserId.lowercased() }) {
                            await MainActor.run { self.favorite = latest }
                            await loadAttachments()
                        }
                    }
                }
            } catch {
            }
        }
    }

    // MARK: - Action Helpers
    var isCurrentUserPost: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id else { return false }
        let reviewUserIdLower = favorite.userId.lowercased()
        let currentIdLower = currentUserId.uuidString.lowercased()
        return reviewUserIdLower == currentIdLower
    }

    // MARK: - Animated Deletion
    func animatedDelete() {
        guard !isDeleting else { return } // Prevent multiple triggers

        // Phase 1: Bubble expand with flash (0.15s)
        withAnimation(.easeOut(duration: 0.15)) {
            deleteScale = 1.1
            deleteRotation = 5.0
            deleteOpacity = 1.2 // Brief bright flash
        }

        // Phase 2: Quick opacity correction (0.05s delay)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.easeOut(duration: 0.05)) {
                deleteOpacity = 0.95
            }
        }

        // Phase 3: Burst collapse (0.2s delay)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            withAnimation(.snareDeleteConfirm) {
                isDeleting = true
                deleteScale = 0.0
                deleteRotation = 25.0
                deleteOpacity = 0.0
            }
        }

        // Phase 4: Trigger actual deletion
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            deletePost()
        }
    }

    func deletePost() {
        Task {
            do {
                if isDiscovery {
                    // Handle discovery deletion
                    try await DiscoveryService.shared.deleteDiscovery(discoveryId: favorite.id)
                    NotificationCenter.default.post(name: .discoveryDeleted, object: favorite.id.uuidString)
                } else {
                    // Handle review deletion
                    switch favorite.itemType {
                    case "song":
                        if let song = favorite.toSong() {
                            try await reviewService.deleteReview(for: song)
                        }
                    case "album":
                        if let album = favorite.toAlbum() {
                            try await reviewService.deleteReview(for: album)
                        }
                    case "artist":
                        if let artistName = favorite.title {
                            try await reviewService.deleteReview(for: artistName)
                        }
                    default:
                        // Fallback to ID-based delete (if supported by backend)
                        try await reviewService.deleteReview(for: favorite.id)
                    }
                    NotificationCenter.default.post(name: .reviewDeleted, object: favorite.id.uuidString)
                }

                await MainActor.run {
                    showSuccessAlert = true
                    // Dismiss after a short delay to allow user to see the success message
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        dismiss()
                    }
                }
            } catch {
                // Handle error - could add error alert here in the future
            }
        }
    }

    func reportPost() {
        showReportSheet = true
    }

    // Add stub for editing posts
    func editPost() {
        // Implement edit post functionality
    }
}
