import SwiftUI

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
                    resultsContent(results)
                        .opacity(animateElements ? 1 : 0)
                        .offset(y: animateElements ? 0 : 30)
                        .animation(.easeOut(duration: 0.8).delay(0.3), value: animateElements)
                }
            }
        }
        .sheet(isPresented: $showingFriendsResults) {
            if let results = results {
                FriendsResultsView(results: results)
            }
        }
        .onAppear {
            loadResults()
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
                
                // If owner-chosen winner exists, show it prominently
                if let winnerId = scenario.winnerSubmissionId,
                   let winner = results.rankedSubmissions.first(where: { $0.submission.id == winnerId }) {
                    WinnerHighlightCard(winner: winner)
                        .padding(.horizontal, 20)
                }
                
                // Enhanced podium
                podiumSection(results)
                
                // All results
                LazyVStack(spacing: 12) {
                    ForEach(results.rankedSubmissions, id: \.submission.id) { item in
                        EnhancedResultCard(
                            submission: item,
                            rank: item.rank,
                            totalVotes: results.totalVotes,
                            isUserSubmission: isUsersSubmission(item)
                        )
                        .opacity(animateElements ? 1 : 0)
                        .scaleEffect(animateElements ? 1 : 0.98)
                    }
                }
                .padding(.horizontal, 20)
                .animation(.spring(response: 0.6, dampingFraction: 0.85), value: animateElements)
                
                // Playlist section if available
                if let playlist = results.playlist {
                    PlaylistSection(playlist: playlist)
                        .padding(.horizontal, 20)
                        .scaleEffect(animateElements ? 1 : 0.9)
                        .animation(.spring(response: 0.8, dampingFraction: 0.7).delay(0.5), value: animateElements)
                }
                
                // Bottom spacing
                Color.clear.frame(height: 40)
            }
            .padding(.top, 20)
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
                let fetchedResults = try await scenarioService.fetchResults(for: scenario)
                await MainActor.run {
                    self.results = fetchedResults
                    self.isLoading = false
                    print("[ScenarioResults] Successfully loaded \(fetchedResults.rankedSubmissions.count) submissions, \(fetchedResults.totalVotes) total votes")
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
                .fill(Color(.secondarySystemBackground))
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
