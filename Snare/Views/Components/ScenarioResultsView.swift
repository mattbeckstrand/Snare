import SwiftUI
import AVFoundation
#if canImport(UIKit)
import UIKit
#endif

struct ScenarioResultsView: View {
    let scenario: Scenario
    @ObservedObject private var scenarioService = ScenarioService.shared
    @Environment(\.dismiss) private var dismiss
    
    // Cache the current user's id for quick comparisons (case-insensitive)
    private var currentUserIdLowercased: String? {
        AuthService.shared.session?.user.id.uuidString.lowercased()
    }
    
    @State private var results: ScenarioResults?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showingFriendsResults = false
    @State private var animateElements = false
    @State private var particleOffset: CGFloat = 0
    @State private var submissionsOrdered: [SubmissionWithSong] = []
    @State private var topReportUserId: String? = nil
    @State private var playbackSongs: [Song] = []
    private var isMockResultsEnabled: Bool { false }
    
    var body: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Custom header with frosted close button
                HStack {
                    FrostedIconButton(systemName: "chevron.left", action: { dismiss() })
                    Spacer()
                    
                    // Friends button with glassmorphism
                    Button("Friends") {
                        showingFriendsResults = true
                    }
                    .disabled(results == nil)
                    .appTextStyle(.secondary)
                    .foregroundColor(.accentColor)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(.secondarySystemBackground))
                    )
                    .scaleEffect(animateElements ? 1 : 0.8)
                    .opacity(animateElements ? 1 : 0)
                    .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.4), value: animateElements)

                    // Top-right options menu (visible to all)
                    Menu {
                        if isOwnerOfScenario {
                            Button(role: .destructive) { deleteScenarioFromTop() } label: {
                                Label("Delete Scenario", systemImage: "trash")
                            }
                        } else {
                            Button(role: .destructive) { if let owner = scenario.ownerId { topReportUserId = owner } } label: {
                                Label("Report", systemImage: "exclamationmark.bubble")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 18, weight: .semibold))
                            .padding(.leading, 8)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                
                if isLoading {
                    Spacer()
                    EnhancedLoadingView()
                    Spacer()
                } else if let errorMessage = errorMessage {
                    Spacer()
                    ErrorView(message: errorMessage)
                    Spacer()
                } else if let results = results {
                    if isMockResultsEnabled {
                        artworkGridContent(results)
                            .opacity(animateElements ? 1 : 0)
                            .offset(y: animateElements ? 0 : 30)
                            .animation(.easeOut(duration: 0.8).delay(0.3), value: animateElements)
                    } else {
                        resultsContent(results)
                            .opacity(animateElements ? 1 : 0)
                            .offset(y: animateElements ? 0 : 30)
                            .animation(.easeOut(duration: 0.8).delay(0.3), value: animateElements)
                    }
                }
            }
        }
        .sheet(isPresented: $showingFriendsResults) {
            if let results = results {
                FriendsResultsView(results: results)
            }
        }
        .sheet(isPresented: Binding<Bool>(
            get: { topReportUserId != nil },
            set: { _ in topReportUserId = nil }
        )) {
            if let owner = scenario.ownerId, owner == topReportUserId, let uuid = UUID(uuidString: owner) {
                ReportUserSheet(reportedUserId: uuid)
            }
        }
        .onAppear {
            if isMockResultsEnabled {
                loadMockResults()
            } else {
                loadResults()
            }
            withAnimation(.easeOut(duration: 0.6).delay(0.1)) {
                animateElements = true
            }
        }
    }
    
    @ViewBuilder
    private func resultsContent(_ results: ScenarioResults) -> some View {
        ScrollView {
            LazyVStack(spacing: 24) {
                // Hero header
                HeroHeader(scenario: scenario, results: results)
                    .scaleEffect(animateElements ? 1 : 0.9)
                    .animation(.spring(response: 0.8, dampingFraction: 0.7).delay(0.1), value: animateElements)
                
                // Playlist-style list (winner first, then chronological)
                PlaylistResultsSection(
                    scenario: scenario,
                    results: results,
                    submissionsOrdered: submissionsOrdered
                )
                .padding(.horizontal, 12)
                .opacity(animateElements ? 1 : 0)
                .offset(y: animateElements ? 0 : 10)
                .animation(.easeOut(duration: 0.5).delay(0.2), value: animateElements)
                
                // Playlist section if available
                if let playlist = results.playlist {
                    PlaylistSection(playlist: playlist)
                        .padding(.horizontal, 20)
                        .scaleEffect(animateElements ? 1 : 0.9)
                        .animation(.spring(response: 0.8, dampingFraction: 0.7).delay(0.5), value: animateElements)
                }
                
                if !playbackSongs.isEmpty {
                    HStack {
                        PlayPlaylistButton(songs: playbackSongs)
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                }
                
                // Bottom spacing
                Color.clear.frame(height: 40)
            }
            .padding(.top, 20)
        }
    }

    private var isOwnerOfScenario: Bool {
        guard scenario.type == .user, let ownerId = scenario.ownerId else { return false }
        guard let current = currentUserIdLowercased else { return false }
        return ownerId.lowercased() == current
    }

    private func deleteScenarioFromTop() {
        Task {
            do {
                try await ScenarioService.shared.deleteUserScenario(id: scenario.id)
                await MainActor.run { dismiss() }
            } catch {
                print("[ScenarioResults] Delete scenario (top menu) failed: \(error)")
            }
        }
    }

    // MARK: - Artwork-first Grid Content (Mock Mode)
    @ViewBuilder
    private func artworkGridContent(_ results: ScenarioResults) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                // Minimal header
                Text(scenario.description)
                    .appTextStyle(.title)
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)

                let columns = [GridItem(.adaptive(minimum: 120), spacing: 12)]
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(submissionsOrdered, id: \.song.id) { group in
                        artworkTile(for: group)
                    }
                }
                .padding(.horizontal, 16)

                Color.clear.frame(height: 40)
            }
            .padding(.top, 20)
        }
    }

    private func artworkTile(for group: SubmissionWithSong) -> some View {
        ZStack(alignment: .bottom) {
            // Use stacked artwork to emphasize multiple submitters
            StackedAlbumArtwork(
                song: group.song,
                submitterCount: group.submitterCount,
                size: 160,
                isWinner: false
            )

            // Bottom gradient with title/artist
            LinearGradient(
                colors: [Color.black.opacity(0.0), Color.black.opacity(0.6)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 70)
            .overlay(
                VStack(alignment: .leading, spacing: 3) {
                    Text(group.song.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(group.song.artist)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(.white.opacity(0.85))
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
                , alignment: .bottomLeading
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Mock Data Loader
    private func loadMockResults() {
        print("[ScenarioResults][MOCK] Loading mock results for scenario id: \(scenario.id)")
        isLoading = true
        errorMessage = nil

        Task { @MainActor in
            // Mock songs for display (no voting)
            let songs: [Song] = [
                Song(id: UUID(), title: "I Know", artist: "Travis Scott", album: "UTOPIA", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b2732c8ff4f2f4b7e513e0b4e0a3", duration: 0, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil),
                Song(id: UUID(), title: "Anti-Hero", artist: "Taylor Swift", album: "Midnights", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b273e6b3b1b5b3219b482d2bf2b1", duration: 0, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil),
                Song(id: UUID(), title: "Kill Bill", artist: "SZA", album: "SOS", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b273f5f1d20b67c14f1bbb7a2b51", duration: 0, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil),
                Song(id: UUID(), title: "As It Was", artist: "Harry Styles", album: "Harry's House", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b27378b0a9fd7b5bf1e9c9d0b146", duration: 0, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil),
                Song(id: UUID(), title: "bad idea right?", artist: "Olivia Rodrigo", album: "GUTS", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b27340b2b58c444ef98a32956543", duration: 0, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil),
                Song(id: UUID(), title: "Essence", artist: "Wizkid", album: "Made In Lagos", albumArtUrl: "https://i.scdn.co/image/ab67616d0000b2731d2d6b4f2d1b7a8e7d77cb54", duration: 0, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil)
            ]

            // Build submission groups with multiple submitters for some songs
            var groups: [SubmissionWithSong] = []
            for (index, song) in songs.enumerated() {
                let submitterCount = (index % 3 == 0) ? 3 : (index % 2 == 0 ? 2 : 1)
                var submitters: [ScenarioSubmission] = []
                for _ in 0..<submitterCount {
                    submitters.append(
                        ScenarioSubmission(
                            id: UUID(),
                            scenarioId: scenario.id,
                            userId: UUID().uuidString,
                            songId: song.id,
                            createdAt: Date(),
                            user: nil,
                            song: song
                        )
                    )
                }
                groups.append(SubmissionWithSong(song: song, submitters: submitters, voteCount: 0))
            }

            // Minimal results struct to satisfy UI; no votes/percentages used in mock grid
            let ranked = groups.enumerated().map { (idx, group) in
                RankedSubmission(submission: group.submitters.first!, voteCount: 0, rank: idx + 1, percentage: 0)
            }

            self.results = ScenarioResults(scenario: scenario, rankedSubmissions: ranked, totalVotes: 0, userRank: nil, playlist: nil)
            self.submissionsOrdered = groups
            self.isLoading = false
            print("[ScenarioResults][MOCK] Loaded groups=\(groups.count) (artwork-first, no votes)")
        }
    }

    @ViewBuilder
    private func podiumSection(_ results: ScenarioResults) -> some View {
        let topThree = Array(results.rankedSubmissions.prefix(3))
        if topThree.count >= 3 {
            EnhancedPodium(submissions: topThree)
                .scaleEffect(animateElements ? 1 : 0.8)
                .animation(
                    .spring(response: 0.9, dampingFraction: 0.6).delay(0.2),
                    value: animateElements
                )
        }
    }

    private func isUsersSubmission(_ item: RankedSubmission) -> Bool {
        guard let current = currentUserIdLowercased else { return false }
        return item.submission.userId.lowercased() == current
    }
    
    private func loadResults() {
        print("[ScenarioResults] Loading results for scenario id: \(scenario.id)")
        isLoading = true
        errorMessage = nil
        
        Task {
            do {
                async let fetchedResultsAsync = scenarioService.fetchResults(for: scenario)
                async let submissionsAsync = scenarioService.fetchSubmissions(for: scenario.id)
                let fetchedResults = try await fetchedResultsAsync
                let ordered = try await submissionsAsync

                // Hydrate grouped submissions with richer Song objects from results (for artwork/title/album)
                var songById: [String: Song] = [:]
                songById.reserveCapacity(fetchedResults.rankedSubmissions.count)
                for ranked in fetchedResults.rankedSubmissions {
                    if let song = ranked.submission.song {
                        songById[song.id.uuidString] = song
                    }
                }
                let mergedOrdered: [SubmissionWithSong] = ordered.map { group in
                    let key = group.song.id.uuidString
                    let hydratedSong = songById[key] ?? group.song
                    return SubmissionWithSong(song: hydratedSong, submitters: group.submitters, voteCount: group.voteCount)
                }

                await MainActor.run {
                    self.results = fetchedResults
                    self.submissionsOrdered = mergedOrdered
                    self.isLoading = false
                    print("[ScenarioResults] Successfully loaded \(fetchedResults.rankedSubmissions.count) submissions, \(fetchedResults.totalVotes) total votes")
                    print("[ScenarioResults] Hydrated grouped submissions with artwork: merged=\(mergedOrdered.count)")
                }
                // Prepare songs for playback (cached playlist tracks if possible)
                Task {
                    var songs: [Song] = []
                    if let playlist = fetchedResults.playlist {
                        do {
                            let cached = try await UserPlaylistService.shared.fetchCachedTracks(for: playlist.id.uuidString)
                            songs = cached
                        } catch {
                            // fallback handled below
                        }
                    }
                    if songs.isEmpty {
                        songs = mergedOrdered.map { $0.song }
                    }
                    await MainActor.run { self.playbackSongs = songs }
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.isLoading = false
                    print("[ScenarioResults] Error loading results: \(error)")
                }
            }
        }
    }
}

// MARK: - Enhanced Components

struct AnimatedBackground: View {
    @State private var animateGradient = false
    
    var body: some View {
        ZStack {
            // Base dark background
            Color.black
            
            // Animated gradient overlay
            backgroundGradient
                .animation(.easeInOut(duration: 8).repeatForever(autoreverses: true), value: animateGradient)
                .onAppear {
                    animateGradient = true
                }
            
            // Subtle noise texture
            noiseTexture
        }
    }
    
    private var backgroundGradient: some View {
        LinearGradient(
            colors: [
                Color.purple.opacity(0.3),
                Color.blue.opacity(0.2),
                Color.indigo.opacity(0.4),
                Color.black
            ],
            startPoint: animateGradient ? .topLeading : .bottomTrailing,
            endPoint: animateGradient ? .bottomTrailing : .topLeading
        )
    }
    
    private var noiseTexture: some View {
        Rectangle()
            .fill(
                RadialGradient(
                    colors: [Color.white.opacity(0.02), Color.clear],
                    center: .center,
                    startRadius: 0,
                    endRadius: 300
                )
            )
    }
}

struct FloatingParticles: View {
    let offset: CGFloat
    
    var body: some View {
        ZStack {
            ForEach(0..<15, id: \.self) { i in
                Circle()
                    .fill(Color.white.opacity(0.1))
                    .frame(width: CGFloat.random(in: 2...6))
                    .position(
                        x: CGFloat.random(in: 0...400),
                        y: CGFloat.random(in: 0...800) + offset
                    )
                    .animation(.linear(duration: Double.random(in: 15...25)).repeatForever(autoreverses: false), value: offset)
            }
        }
    }
}

struct HeroHeader: View {
    let scenario: Scenario
    let results: ScenarioResults
    
    var body: some View {
        VStack(spacing: 16) {
            // Description only (no title)
            Text(scenario.description)
                .appTextStyle(.title)
                .foregroundColor(.primary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
            
            // Stats chips with enhanced styling
            HStack(spacing: 12) {
                StatChip(
                    icon: "music.note",
                    text: "\(results.rankedSubmissions.count)",
                    label: "songs",
                    color: .blue
                )
                
                StatChip(
                    icon: "heart.fill",
                    text: "\(results.totalVotes)",
                    label: "votes",
                    color: .purple
                )
                
                if let userRank = results.userRank {
                    StatChip(
                        icon: "trophy.fill",
                        text: "#\(userRank)",
                        label: "your rank",
                        color: .green
                    )
                }
            }
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.systemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.15), lineWidth: 0.5)
                )
        )
        .padding(.horizontal, 20)
    }
}

struct StatChip: View {
    let icon: String
    let text: String
    let label: String
    let color: Color
    
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .appTextStyle(.caption)
                .foregroundColor(color)
            
            VStack(alignment: .leading, spacing: 1) {
                Text(text)
                    .appTextStyle(.body)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                
                Text(label)
                    .appTextStyle(.footnote)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(color.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(color.opacity(0.25), lineWidth: 0.5)
                )
        )
    }
}

struct EnhancedPodium: View {
    let submissions: [RankedSubmission]
    
    var body: some View {
        VStack(spacing: 20) {
            Text("🏆 Top 3")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .shadow(color: .yellow.opacity(0.5), radius: 8, x: 0, y: 0)
            
            HStack(alignment: .bottom, spacing: 16) {
                // 2nd place
                if submissions.count > 1 {
                    PodiumPlace(submission: submissions[1], rank: 2, height: 100)
                }
                
                // 1st place (tallest)
                PodiumPlace(submission: submissions[0], rank: 1, height: 140)
                
                // 3rd place
                if submissions.count > 2 {
                    PodiumPlace(submission: submissions[2], rank: 3, height: 80)
                }
            }
        }
        .padding(.horizontal, 20)
    }
}

struct PodiumPlace: View {
    let submission: RankedSubmission
    let rank: Int
    let height: CGFloat
    
    private var rankColor: Color {
        switch rank {
        case 1: return .yellow
        case 2: return .gray
        case 3: return .orange
        default: return .blue
        }
    }
    
    private var rankEmoji: String {
        switch rank {
        case 1: return "🥇"
        case 2: return "🥈"
        case 3: return "🥉"
        default: return "🏆"
        }
    }
    
    private var percentageRing: some View {
        ZStack {
            Circle()
                .stroke(Color.secondary.opacity(0.2), lineWidth: 3)
                .frame(width: 40, height: 40)
            
            Circle()
                .trim(from: 0, to: CGFloat(submission.percentage) / 100)
                .stroke(rankColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(width: 40, height: 40)
                .rotationEffect(.degrees(-90))
            
            Text("\(Int(submission.percentage))%")
                .appTextStyle(.footnote)
                .foregroundColor(.primary)
        }
    }
    
    var body: some View {
        VStack(spacing: 12) {
            // Rank badge
            Text(rankEmoji)
                .font(.system(size: 32))
            
            // Song artwork with enhanced styling
            ZStack {
                if let song = submission.submission.song {
                    ArtworkView(item: .song(song))
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(rankColor.opacity(0.6), lineWidth: 2)
                        )
                        .shadow(color: rankColor.opacity(0.4), radius: 8, x: 0, y: 4)
                } else {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.gray.opacity(0.3))
                        .frame(width: 64, height: 64)
                        .overlay(
                            Image(systemName: "music.note")
                                .foregroundColor(.gray)
                        )
                }
            }
            
            // Song info
            VStack(spacing: 4) {
                Text(submission.submission.song?.title ?? "Unknown")
                    .appTextStyle(.secondary)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                
                Text(submission.submission.song?.artist ?? "Unknown Artist")
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 80)
            
            // Vote percentage with animated ring
            percentageRing
            
            // Podium base with gradient
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [rankColor.opacity(0.3), rankColor.opacity(0.1)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 90, height: height)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(rankColor.opacity(0.5), lineWidth: 1)
                )
                .shadow(color: rankColor.opacity(0.3), radius: 8, x: 0, y: 4)
        }
    }
}

struct EnhancedResultCard: View {
    let submission: RankedSubmission
    let rank: Int
    let totalVotes: Int
    let isUserSubmission: Bool
    
    private var voteDisplay: some View {
        VStack(alignment: .trailing, spacing: 6) {
            // Percentage ring
            ZStack {
                Circle()
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 2.5)
                    .frame(width: 32, height: 32)
                
                Circle()
                    .trim(from: 0, to: CGFloat(submission.percentage) / 100)
                    .stroke(
                        LinearGradient(
                            colors: [Color.blue, Color.purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                    )
                    .frame(width: 32, height: 32)
                    .rotationEffect(.degrees(-90))
                
                Text("\(Int(submission.percentage))%")
                    .appTextStyle(.footnote)
                    .foregroundColor(.primary)
            }
            
            // Vote count
            Text("\(submission.voteCount) votes")
                .appTextStyle(.footnote)
                .foregroundColor(.secondary)
        }
    }
    
    var body: some View {
        HStack(spacing: 16) {
            // Rank badge
            ZStack {
                Circle()
                    .fill(isUserSubmission ? AppColors.accent.opacity(0.15) : Color(.secondarySystemBackground))
                    .frame(width: 36, height: 36)
                    .overlay(
                        Circle()
                            .strokeBorder(isUserSubmission ? AppColors.accent.opacity(0.5) : Color.secondary.opacity(0.3), lineWidth: 1)
                    )
                
                Text("#\(rank)")
                    .appTextStyle(.caption)
                    .fontWeight(.bold)
                    .foregroundColor(isUserSubmission ? AppColors.accent : .primary)
            }
            
            // Song artwork with enhanced styling
            Group {
                if let song = submission.submission.song {
                    ArtworkView(item: .song(song))
                } else {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.gray.opacity(0.3))
                        .overlay(
                            Image(systemName: "music.note")
                                .foregroundColor(.gray)
                        )
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.secondary.opacity(0.2), lineWidth: 0.5)
            )
            
            // Song info with better typography
            VStack(alignment: .leading, spacing: 4) {
                Text(submission.submission.song?.title ?? "Unknown")
                    .appTextStyle(.body)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                    .lineLimit(2)
                
                Text(submission.submission.song?.artist ?? "Unknown Artist")
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            // Enhanced vote display
            voteDisplay
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(
                            isUserSubmission ? 
                            AppColors.accent.opacity(0.4) : 
                            Color.secondary.opacity(0.15),
                            lineWidth: isUserSubmission ? 1 : 0.5
                        )
                )
        )
    }
}

struct WinnerHighlightCard: View {
    let winner: RankedSubmission
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "crown.fill").foregroundColor(.yellow)
                Text("Owner's Pick")
                    .appTextStyle(.secondary)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
            }
            HStack(spacing: 12) {
                if let song = winner.submission.song {
                    ArtworkView(item: .song(song))
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(winner.submission.song?.title ?? "Unknown")
                        .appTextStyle(.body)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                        .lineLimit(2)
                    Text(winner.submission.song?.artist ?? "Unknown Artist")
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.yellow.opacity(0.4), lineWidth: 1)
                )
        )
    }
}

struct EnhancedLoadingView: View {
    @State private var isAnimating = false
    
    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 4)
                    .frame(width: 60, height: 60)
                
                Circle()
                    .trim(from: 0, to: 0.3)
                    .stroke(
                        LinearGradient(
                            colors: [Color.blue, Color.purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )
                    .frame(width: 60, height: 60)
                    .rotationEffect(.degrees(isAnimating ? 360 : 0))
                    .animation(.linear(duration: 1).repeatForever(autoreverses: false), value: isAnimating)
            }
            
            Text("Loading Results...")
                .appTextStyle(.body)
                .fontWeight(.medium)
                .foregroundColor(.primary)
        }
        .onAppear {
            isAnimating = true
        }
    }
}

struct ErrorView: View {
    let message: String
    
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundColor(.orange)
            
            Text("Error Loading Results")
                .appTextStyle(.sectionTitle)
                .foregroundColor(.primary)
            
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
                .padding(.horizontal, 40)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.2), lineWidth: 1)
                )
        )
        .padding(.horizontal, 20)
    }
}

// MARK: - Existing Components (Updated)

struct FriendsResultsView: View {
    let results: ScenarioResults
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            VStack {
                Text("Friends results coming soon!")
                    .foregroundColor(.secondary)
            }
            .navigationTitle("Friends Results")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

struct PlaylistSection: View {
    let playlist: ScenarioPlaylist
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "music.note.list")
                    .foregroundColor(.blue)
                Text("Generated Playlist")
                    .appTextStyle(.sectionTitle)
                    .foregroundColor(.primary)
                Spacer()
            }
            
            Text(playlist.title)
                .appTextStyle(.body)
                .foregroundColor(.secondary)
            
            Text("\(playlist.songIds.count) songs")
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
            
            // Note: Playlist streaming links would be added here when available
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.15), lineWidth: 0.5)
                )
        )
    }
}

// MARK: - Playlist-style Results Section

private struct PlaylistResultsSection: View {
    let scenario: Scenario
    let results: ScenarioResults
    let submissionsOrdered: [SubmissionWithSong]
    @State private var expanded: Bool = true
    @State private var winnerSubmissionIdOverride: UUID? = nil
    @State private var reportUserId: String? = nil
    @State private var selectedSongForDetail: Song? = nil
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Winner (either owner's pick or first in chronological if winnerSubmissionId exists)
            if let winnerRow = winnerRow {
                WinnerRowView(row: winnerRow)
                    .contentShape(Rectangle())
                    .onTapGesture { selectedSongForDetail = winnerRow.song }
            }
            
            // Chronological list of all songs with submitter info (excludes winner)
            if !displayRows.isEmpty {
                VStack(spacing: 8) {
                    ForEach(displayRows, id: \.id) { row in
                        ResultsPlaylistSongRow(row: row)
                            .contentShape(Rectangle())
                            .onTapGesture { selectedSongForDetail = row.song }
                    }
                }
            }
        }
        .sheet(isPresented: Binding<Bool>(
            get: { reportUserId != nil },
            set: { _ in reportUserId = nil }
        )) {
            if let uid = reportUserId, let uuid = UUID(uuidString: uid) {
                ReportUserSheet(reportedUserId: uuid)
            }
        }
        .sheet(item: Binding<Song?>(
            get: { selectedSongForDetail },
            set: { selectedSongForDetail = $0 }
        )) { song in
            NewSongDetailView(song: song)
        }
    }
    
    private var effectiveWinnerId: UUID? { winnerSubmissionIdOverride ?? scenario.winnerSubmissionId }
    
    private var winnerRow: PlaylistSongRowModel? {
        guard let winnerId = effectiveWinnerId else { 
            print("[ScenarioResults] No winnerSubmissionId")
            return nil 
        }
        print("[ScenarioResults] Looking for winner: \(winnerId)")
        
        // Find the RankedSubmission for winner to know vote stats if needed
        let ranked = results.rankedSubmissions.first { $0.submission.id == winnerId }
        print("[ScenarioResults] Ranked submission found: \(ranked != nil)")
        
        // Find the group for the winner song including all submitters
        print("[ScenarioResults] Checking \(submissionsOrdered.count) submission groups")
        for (index, group) in submissionsOrdered.enumerated() {
            print("[ScenarioResults] Group \(index): song=\(group.song.title), submitters=\(group.submitters.map { $0.id })")
        }
        
        if let group = submissionsOrdered.first(where: { $0.submitters.contains(where: { $0.id == winnerId }) }) {
            print("[ScenarioResults] Found winner group: \(group.song.title) by \(group.song.artist)")
            return PlaylistSongRowModel(
                _id: "winner-\(winnerId.uuidString)",
                song: group.song,
                submitters: group.submitters,
                isWinner: true
            )
        }
        print("[ScenarioResults] Winner group not found!")
        return nil
    }
    
    private var displayRows: [PlaylistSongRowModel] {
        // Build rows from chronological groups
        var rows: [PlaylistSongRowModel] = submissionsOrdered.map { g in
            PlaylistSongRowModel(
                _id: g.song.id.uuidString,
                song: g.song,
                submitters: g.submitters,
                isWinner: effectiveWinnerId.map { winId in g.submitters.contains(where: { $0.id == winId }) } ?? false
            )
        }
        // If winner exists, exclude it from this list (it's shown in the winner section)
        if let winId = effectiveWinnerId {
            rows.removeAll { model in
                model.submitters.contains(where: { $0.id == winId })
            }
        }
        return rows
    }

    private var isOwner: Bool {
        guard scenario.type == .user, let ownerId = scenario.ownerId else { return false }
        guard let current = AuthService.shared.session?.user.id.uuidString.lowercased() else { return false }
        return ownerId.lowercased() == current
    }

    private func crownWinner(submissionId: UUID) {
        Task {
            do {
                try await ScenarioService.shared.selectWinner(scenarioId: scenario.id, submissionId: submissionId)
                await MainActor.run { self.winnerSubmissionIdOverride = submissionId }
            } catch {
                print("[ScenarioResults] Crown winner failed: \(error)")
            }
        }
    }

    private func deleteScenario() {
        Task {
            do {
                try await ScenarioService.shared.deleteUserScenario(id: scenario.id)
                await MainActor.run { dismiss() }
            } catch {
                print("[ScenarioResults] Delete scenario failed: \(error)")
            }
        }
    }
}

private struct PlaylistSongRowModel: Identifiable {
    let _id: String
    var id: String { _id }
    let song: Song
    let submitters: [ScenarioSubmission]
    let isWinner: Bool
}

private struct WinnerRowView: View {
    let row: PlaylistSongRowModel
    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(item: .song(row.song))
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(row.song.title)
                        .appTextStyle(.body)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    Image(systemName: "crown.fill")
                        .foregroundColor(.yellow)
                }
                Text(row.song.artist)
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if let user = row.submitters.first?.user {
                ProfileAvatar(avatarUrl: user.avatar_url, size: 28)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(.systemBackground))
        )
        .padding(.horizontal, 8)
    }
}

private struct ResultsPlaylistSongRow: View {
    let row: PlaylistSongRowModel
    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(item: .song(row.song))
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(row.song.title)
                        .appTextStyle(.body)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    if row.isWinner {
                        Image(systemName: "crown.fill")
                            .foregroundColor(.yellow)
                    }
                }
                Text(row.song.artist)
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if let user = row.submitters.first?.user {
                ProfileAvatar(avatarUrl: user.avatar_url, size: 26)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(.systemBackground))
        )
        .padding(.horizontal, 8)
    }
}

private struct SubmitterLine: View {
    let submitters: [ScenarioSubmission]
    @State private var selectedProfileId: String?
    
    var body: some View {
        let validSubmitters = Array(submitters.prefix(3).compactMap { sub in
            sub.user != nil ? sub : nil
        })
        let more = max(0, submitters.count - validSubmitters.count)
        
        if validSubmitters.isEmpty {
            Text("Submitted by \(submitters.count) user\(submitters.count == 1 ? "" : "s")")
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
        } else {
            HStack(spacing: 4) {
                Text("Submitted by")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                
                ForEach(Array(validSubmitters.enumerated()), id: \.offset) { index, sub in
                    if let user = sub.user {
                        Button(action: {
                            selectedProfileId = user.id
                        }) {
                            Text("\(user.displayName ?? user.username ?? "User")")
                                .font(.caption2)
                                .foregroundColor(.blue)
                                .underline()
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        if index < validSubmitters.count - 1 {
                            Text(", ")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                if more > 0 {
                    Text(" +\(more) more")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            .lineLimit(1)
            .sheet(isPresented: Binding<Bool>(
                get: { selectedProfileId != nil },
                set: { _ in selectedProfileId = nil }
            )) {
                if let profileId = selectedProfileId, let uuid = UUID(uuidString: profileId) {
                    UserProfileView(userID: uuid)
                }
            }
        }
    }
}

private struct RowActions: View {
    let song: Song
    var compact: Bool = false
    @State private var showShare = false
    var body: some View {
        HStack(spacing: compact ? 8 : 10) {
            // 30s preview if available
            if let preview = song.previewUrl, !preview.isEmpty, let url = URL(string: preview) {
                PreviewButton(url: url, compact: compact)
            }
            // Deep link to provider (Apple/Spotify)
            OpenInProviderButtonView(song: song, compact: true)
            // Share system
            Button(action: { showShare = true }) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: compact ? 14 : 16, weight: .semibold))
            }
            .buttonStyle(PlainButtonStyle())
            .sheet(isPresented: $showShare) {
                let shareText = "\(song.title) — \(song.artist) on Snare"
                ActivityViewControllerRepresentable(activityItems: [shareText])
            }
        }
    }
}

private struct PreviewButton: View {
    let url: URL
    var compact: Bool = false
    @State private var isPlaying = false
    @State private var player: AVPlayer? = nil
    var body: some View {
        Button(action: toggle) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: compact ? 14 : 16, weight: .semibold))
        }
        .buttonStyle(PlainButtonStyle())
    }
    private func toggle() {
        if player == nil {
            player = AVPlayer(url: url)
        }
        if isPlaying {
            player?.pause()
        } else {
            player?.seek(to: .zero)
            player?.play()
        }
        isPlaying.toggle()
    }
}

// UIKit share sheet wrapper
private struct ActivityViewControllerRepresentable: UIViewControllerRepresentable {
    let activityItems: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Stacked Album Artwork

private struct StackedAlbumArtwork: View {
    let song: Song
    let submitterCount: Int
    let size: CGFloat
    let isWinner: Bool
    
    var body: some View {
        ZStack {
            if submitterCount > 1 {
                // Multi-submitter stacked effect
                stackedArtwork
            } else {
                // Single artwork
                singleArtwork
            }
        }
        .frame(width: size, height: size)
    }
    
    @ViewBuilder
    private var stackedArtwork: some View {
        ZStack {
            // Background cards (shadows of multiple submissions)
            if submitterCount > 2 {
                RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                    .fill(Color(.tertiarySystemBackground))
                    .frame(width: size * 0.92, height: size * 0.92)
                    .offset(x: size * 0.08, y: size * 0.08)
                    .shadow(color: Color.black.opacity(0.1), radius: 2, x: 1, y: 1)
            }
            
            if submitterCount > 1 {
                RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
                    .frame(width: size * 0.96, height: size * 0.96)
                    .offset(x: size * 0.04, y: size * 0.04)
                    .shadow(color: Color.black.opacity(0.15), radius: 3, x: 1, y: 1)
            }
            
            // Main artwork (front)
            mainArtwork
                .shadow(color: Color.black.opacity(0.2), radius: 4, x: 2, y: 2)
        }
    }
    
    @ViewBuilder
    private var singleArtwork: some View {
        mainArtwork
    }
    
    @ViewBuilder
    private var mainArtwork: some View {
        ArtworkView(item: .song(song))
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
                    .strokeBorder(
                        isWinner ? 
                        LinearGradient(
                            colors: [Color.yellow.opacity(0.8), Color.orange.opacity(0.6)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ) :
                        LinearGradient(
                            colors: [Color.secondary.opacity(0.3), Color.secondary.opacity(0.1)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: isWinner ? 2 : 1
                    )
            )
            .overlay(
                // Submitter count badge
                submitterCount > 1 ? AnyView(submitterCountBadge) : AnyView(EmptyView()),
                alignment: .topTrailing
            )
    }
    
    @ViewBuilder
    private var submitterCountBadge: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.blue, Color.purple],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size * 0.35, height: size * 0.35)
                .shadow(color: Color.black.opacity(0.3), radius: 2, x: 1, y: 1)
            
            Text("\(submitterCount)")
                .font(.system(size: size * 0.16, weight: .bold, design: .rounded))
                .foregroundColor(.white)
        }
        .offset(x: size * 0.1, y: -size * 0.1)
    }
}
