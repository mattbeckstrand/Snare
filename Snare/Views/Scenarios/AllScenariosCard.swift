import SwiftUI
import Kingfisher
import UIKit

// MARK: - All Scenarios Card (extracted from DiscoverView)
struct AllScenariosCard: View {
    let scenarioWithStats: ScenarioWithStats
    let onViewResults: ((Scenario) -> Void)?
    let onSubmitSong: ((Scenario) -> Void)?
    let onVoteSongs: ((Scenario) -> Void)?
    let onPickWinner: ((Scenario) -> Void)?
    @State private var ownerProfile: Profile? = nil
    @State private var isLoadingOwner: Bool = false
    @State private var isExpanded: Bool = false
    @State private var recentParticipants: [Profile] = []
    @State private var participantCount: Int = 0
    @State private var showDetail: Bool = false

    private var isEndingSoon: Bool {
        return !scenarioWithStats.isExpired && scenarioWithStats.timeRemaining > 0 && scenarioWithStats.timeRemaining < 3 * 3600
    }

    private var timeRemainingText: String? {
        guard !scenarioWithStats.isExpired && scenarioWithStats.timeRemaining > 0 else { return nil }
        let seconds = Int(scenarioWithStats.timeRemaining)
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3600
        let minutes = (seconds % 3600) / 60
        if days > 0 { return "\(days)d \(hours)h left" }
        if hours > 0 { return "\(hours)h \(minutes)m left" }
        return "\(minutes)m left"
    }

    var body: some View {
        Group {
            if scenarioWithStats.isExpired {
                EndedScenarioPlaylistCard(
                    scenarioWithStats: scenarioWithStats,
                    onViewResults: { onViewResults?(scenarioWithStats.scenario) },
                    onPickWinner: {
                        if let onPickWinner = onPickWinner {
                            onPickWinner(scenarioWithStats.scenario)
                        } else {
                            onVoteSongs?(scenarioWithStats.scenario)
                        }
                    }
                )
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center, spacing: 10) {
                        if let ownerId = scenarioWithStats.scenario.ownerId {
                            if let profile = ownerProfile {
                                ProfileAvatar(avatarUrl: profile.avatar_url, size: 26, userId: profile.id)
                                Text(profile.displayName ?? profile.username ?? "")
                                    .appTextStyle(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            } else {
                                ProfileAvatar(avatarUrl: nil, size: 26, userId: ownerId)
                            }
                        }
                        Spacer()
                        if let remaining = timeRemainingText {
                            Text(remaining)
                                .appTextStyle(.caption)
                                .foregroundColor(.secondary)
                                .fontWeight(.medium)
                        }
                    }

                    HStack(alignment: .top, spacing: 12) {
                        Rectangle()
                            .fill(Color.secondary.opacity(0.3))
                            .frame(width: 2)
                            .frame(minHeight: 60)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Text(scenarioWithStats.scenario.description)
                                .font(.system(size: 20, weight: .medium))
                                .lineSpacing(3)
                                .foregroundColor(Color(.label))
                                .lineLimit(isExpanded ? nil : 3)
                                .fixedSize(horizontal: false, vertical: true)
                            
                            if scenarioWithStats.scenario.description.count > 140 {
                                Button(action: { 
                                    withAnimation(.easeInOut(duration: 0.2)) { 
                                        isExpanded.toggle() 
                                    }
                                }) {
                                    Text(isExpanded ? "See less" : "See more")
                                        .appTextStyle(.caption)
                                        .foregroundColor(.secondary)
                                        .fontWeight(.medium)
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.bottom, 12)

                    if !recentParticipants.isEmpty {
                        HStack(spacing: 8) {
                            HStack(spacing: -8) {
                                ForEach(Array(recentParticipants.prefix(4).enumerated()), id: \.offset) { index, participant in
                                    ProfileAvatar(avatarUrl: participant.avatar_url, size: 24, userId: participant.id)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(Color(.systemBackground), lineWidth: 1.5)
                                        )
                                        .zIndex(Double(4 - index))
                                }
                            }
                            
                            Text(participantCountText)
                                .appTextStyle(.caption)
                                .foregroundColor(.secondary)
                                .fontWeight(.medium)
                            
                            Spacer()
                        }
                    }
                    
                    if scenarioWithStats.isExpired {
                        primaryButton(title: "View Results", icon: "trophy") { onViewResults?(scenarioWithStats.scenario) }
                    } else {
                        if scenarioWithStats.canSubmit {
                            // Show owner's overlay action only; avoid duplicate CTA here
                            if scenarioWithStats.submissionCount == 0 {
                                EmptyView()
                            }
                        } else if scenarioWithStats.canVote {
                            primaryButton(title: "Vote & View Songs", icon: "hand.thumbsup") { onVoteSongs?(scenarioWithStats.scenario) }
                        } else {
                            primaryButton(title: "View Songs", icon: "music.note.list") { onVoteSongs?(scenarioWithStats.scenario) }
                        }
                    }
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(.tertiarySystemBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Color.secondary.opacity(0.12), lineWidth: 0.5)
                )
                .overlay(alignment: .bottomTrailing) {
                    if let currentUserId = AuthService.shared.session?.user.id.uuidString,
                       let ownerId = scenarioWithStats.scenario.ownerId,
                       currentUserId.lowercased() == ownerId.lowercased() {
                        Button(action: { onVoteSongs?(scenarioWithStats.scenario) }) {
                            Text("View submissions (\(scenarioWithStats.submissionCount))")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .padding(.trailing, 16)
                        .padding(.bottom, 16)
                    } else {
                        if scenarioWithStats.canSubmit {
                            Button(action: { 
                                onSubmitSong?(scenarioWithStats.scenario)
                            }) {
                                Text("+ Submit Song")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(PlainButtonStyle())
                            .padding(.trailing, 16)
                            .padding(.bottom, 16)
                        } else if scenarioWithStats.isExpired {
                            Button(action: { onViewResults?(scenarioWithStats.scenario) }) {
                                HStack(spacing: 4) {
                                    Text("View Results")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(.secondary)
                                    Image(systemName: "trophy")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.secondary)
                                }
                            }
                            .buttonStyle(PlainButtonStyle())
                            .padding(.trailing, 16)
                            .padding(.bottom, 16)
                        }
                    }
                }
                .task { 
                    await loadOwnerProfileIfNeeded()
                    await loadParticipants()
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            #if canImport(UIKit)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            #endif
            print("[Scenarios][AllScenariosCard] tap detected scenario_id=\(scenarioWithStats.scenario.id) expired=\(scenarioWithStats.isExpired)")
            if scenarioWithStats.isExpired {
                onViewResults?(scenarioWithStats.scenario)
            } else {
                showDetail = true
            }
        }
        .sheet(isPresented: $showDetail) {
            ScenarioDetailView(scenarioWithStats: scenarioWithStats)
                .onAppear {
                    print("[Scenarios][AllScenariosCard] presenting ScenarioDetailView id=\(scenarioWithStats.scenario.id)")
                }
        }
    }

    private var participantCountText: String {
        if participantCount <= 1 { return "1 person joined" }
        return "\(participantCount) people joined"
    }

    private func primaryButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color(.tertiarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(Color.secondary.opacity(0.28), lineWidth: 1)
            )
        }
        .buttonStyle(PlainButtonStyle())
        .frame(maxWidth: .infinity)
    }

    private func secondaryButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
                .fontWeight(.medium)
        }
        .buttonStyle(PlainButtonStyle())
        .frame(maxWidth: .infinity)
    }

    private func loadOwnerProfileIfNeeded() async {
        guard !isLoadingOwner else { return }
        let scenario = scenarioWithStats.scenario
        guard scenario.type == .user, let ownerId = scenario.ownerId, !ownerId.isEmpty else { return }
        isLoadingOwner = true
        defer { isLoadingOwner = false }
        do {
            let profile = try await ProfileService.shared.fetchUserProfile(userId: ownerId)
            await MainActor.run { self.ownerProfile = profile }
        } catch {
        }
    }

    private func loadParticipants() async {
        await MainActor.run {
            participantCount = scenarioWithStats.submissionCount
            if participantCount > 0 {
                recentParticipants = []
            }
        }
    }
}

// MARK: - Ended Scenario Card (Playlist-style preview)
private struct EndedScenarioPlaylistCard: View {
    let scenarioWithStats: ScenarioWithStats
    let onViewResults: (() -> Void)?
    let onPickWinner: (() -> Void)?
    
    @State private var previewGroups: [SubmissionWithSong] = []
    @State private var isLoadingPreview = false
    @State private var ownerProfile: Profile? = nil
    
    private var isCurrentUserOwner: Bool {
        guard let current = AuthService.shared.session?.user.id.uuidString.lowercased(),
              let owner = scenarioWithStats.scenario.ownerId?.lowercased() else { return false }
        return current == owner
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Owner info row (if user scenario)
            if let ownerId = scenarioWithStats.scenario.ownerId, !ownerId.isEmpty {
                HStack(spacing: 8) {
                    ProfileAvatar(avatarUrl: ownerProfile?.avatar_url, size: 22, userId: ownerProfile?.id ?? ownerId)
                    Text(ownerProfile?.displayName ?? ownerProfile?.username ?? "")
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    Spacer()
                }
            }
            Text(scenarioWithStats.scenario.description)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.primary)
                .lineLimit(2)
            if previewGroups.isEmpty {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(.tertiarySystemBackground))
                    .frame(maxWidth: .infinity, minHeight: 64, maxHeight: 64)
                    .overlay(
                        HStack(spacing: -24) {
                            Spacer(minLength: 0)
                            ForEach(0..<5, id: \.self) { i in
                                AlbumCoverPlaceholderView(size: 64)
                                    .zIndex(Double(5 - i)) // leftmost on top
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.horizontal, 12)
                    )
            } else {
                let maxCount = min(previewGroups.count, 8)
                let groups = Array(previewGroups.prefix(maxCount))
                HStack(spacing: -24) {
                    Spacer(minLength: 0)
                    ForEach(Array(groups.enumerated()), id: \.offset) { index, group in
                        if FeatureFlags.enableMockScenarioResults {
                            AlbumCoverPlaceholderView(size: 64)
                                .zIndex(Double(maxCount - index))
                        } else {
                            ArtworkView(item: .song(group.song))
                                .frame(width: 64, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(Color(.systemBackground), lineWidth: 1)
                                )
                                .zIndex(Double(maxCount - index))
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 64, maxHeight: 64, alignment: .trailing)
                .padding(.horizontal, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color.secondary.opacity(0.15), lineWidth: 0.5)
        )
        .onAppear(perform: loadPreviewGroups)
        .task { await loadOwnerProfileIfNeeded() }
    }
    
    private func loadPreviewGroups() {
        if isLoadingPreview { return }
        isLoadingPreview = true
        Task {
            defer { isLoadingPreview = false }
            // If mock mode is enabled, use local dummy data for an immediate visual
            if FeatureFlags.enableMockScenarioResults {
                var groups: [SubmissionWithSong] = []
                let songs: [Song] = [
                    Song(id: UUID(), title: "I Know", artist: "Travis Scott", album: "UTOPIA", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b2732c8ff4f2f4b7e513e0b4e0a3", duration: 0, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil),
                    Song(id: UUID(), title: "Anti-Hero", artist: "Taylor Swift", album: "Midnights", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b273e6b3b1b5b3219b482d2bf2b1", duration: 0, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil),
                    Song(id: UUID(), title: "Kill Bill", artist: "SZA", album: "SOS", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b273f5f1d20b67c14f1bbb7a2b51", duration: 0, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil),
                    Song(id: UUID(), title: "As It Was", artist: "Harry Styles", album: "Harry's House", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b27378b0a9fd7b5bf1e9c9d0b146", duration: 0, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil),
                    Song(id: UUID(), title: "bad idea right?", artist: "Olivia Rodrigo", album: "GUTS", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b27340b2b58c444ef98a32956543", duration: 0, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil)
                ]
                // Create varying submitter counts to simulate popularity
                for (index, song) in songs.enumerated() {
                    let submitterCount = (index == 0 ? 5 : (index == 1 ? 4 : (index == 2 ? 3 : 2)))
                    var submitters: [ScenarioSubmission] = []
                    let baseDate = Date().addingTimeInterval(-Double(index) * 3600)
                    for j in 0..<submitterCount {
                        submitters.append(
                            ScenarioSubmission(
                                id: UUID(),
                                scenarioId: scenarioWithStats.scenario.id,
                                userId: UUID().uuidString,
                                songId: song.id,
                                createdAt: baseDate.addingTimeInterval(Double(j) * 60),
                                user: nil,
                                song: song
                            )
                        )
                    }
                    groups.append(SubmissionWithSong(song: song, submitters: submitters, voteCount: 0))
                }
                // Sort by most submitted then earliest, and move a mock winner (index 2) to front
                groups.sort { a, b in
                    if a.submitterCount != b.submitterCount { return a.submitterCount > b.submitterCount }
                    let da = a.submitters.first?.createdAt ?? Date.distantFuture
                    let db = b.submitters.first?.createdAt ?? Date.distantFuture
                    return da < db
                }
                if groups.count > 2 {
                    let winner = groups.remove(at: 2)
                    groups.insert(winner, at: 0)
                }
                await MainActor.run { self.previewGroups = groups }
                // Prefetch artwork to ensure real covers display immediately
                await prefetchArtwork(for: groups.prefix(8))
                return
            }
            do {
                let details = try await ScenarioService.shared.fetchScenarioDetails(scenarioId: scenarioWithStats.scenario.id)
                let winnerId = scenarioWithStats.scenario.winnerSubmissionId
                var groups = details.submissions
                groups.sort { a, b in
                    if a.submitterCount != b.submitterCount { return a.submitterCount > b.submitterCount }
                    let da = a.submitters.first?.createdAt ?? Date.distantFuture
                    let db = b.submitters.first?.createdAt ?? Date.distantFuture
                    return da < db
                }
                if let win = winnerId, let idx = groups.firstIndex(where: { $0.submitters.contains(where: { $0.id == win }) }) {
                    let w = groups.remove(at: idx)
                    groups.insert(w, at: 0)
                }
                await MainActor.run { self.previewGroups = groups }
                await prefetchArtwork(for: groups.prefix(8))
            } catch {
            }
        }
    }

    private func prefetchArtwork(for groups: ArraySlice<SubmissionWithSong>) async {
        for group in groups {
            let item = ArtworkItem.song(group.song)
            if let url = await ArtworkService.shared.resolveArtworkURL(for: item, size: CGSize(width: 128, height: 128)) {
                do {
                    let (data, _) = try await URLSession.shared.data(from: url)
                    if let img = UIImage(data: data) {
                        try await KingfisherManager.shared.cache.store(img, forKey: item.cacheKey)
                        try await KingfisherManager.shared.cache.store(img, forKey: url.absoluteString)
                    }
                } catch {
                    // Best effort prefetch; ignore errors
                }
            }
        }
    }

    private func loadOwnerProfileIfNeeded() async {
        let scenario = scenarioWithStats.scenario
        guard scenario.type == .user, let ownerId = scenario.ownerId, !ownerId.isEmpty else { return }
        do {
            let profile = try await ProfileService.shared.fetchUserProfile(userId: ownerId)
            await MainActor.run { self.ownerProfile = profile }
        } catch {
        }
    }

    // MARK: - Placeholder that looks like real album cover
    private struct AlbumCoverPlaceholderView: View {
        let size: CGFloat
        var body: some View {
            ZStack {
                // Base gradient
                LinearGradient(
                    colors: [
                        Color(red: 0.20, green: 0.18, blue: 0.45),
                        Color(red: 0.36, green: 0.16, blue: 0.58),
                        Color(red: 0.70, green: 0.13, blue: 0.32)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                // Soft vignette
                RadialGradient(
                    colors: [Color.black.opacity(0.0), Color.black.opacity(0.25)],
                    center: .center,
                    startRadius: 0,
                    endRadius: size
                )
                // Music note icon
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.38, weight: .semibold))
                    .foregroundColor(.white.opacity(0.85))
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
            )
        }
    }
}

private struct StackedAlbumArtworkMini: View {
    let song: Song
    let submitterCount: Int
    let size: CGFloat
    let isWinner: Bool
    
    var body: some View {
        ZStack {
            if submitterCount > 2 {
                RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                    .fill(Color(.tertiarySystemBackground))
                    .frame(width: size * 0.9, height: size * 0.9)
                    .offset(x: size * 0.08, y: size * 0.08)
            }
            if submitterCount > 1 {
                RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
                    .frame(width: size * 0.95, height: size * 0.95)
                    .offset(x: size * 0.04, y: size * 0.04)
            }
            ArtworkView(item: .song(song))
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
                        .strokeBorder(isWinner ? Color.yellow.opacity(0.6) : Color.secondary.opacity(0.2), lineWidth: isWinner ? 1.5 : 1)
                )
        }
        .frame(width: size, height: size)
    }
}


