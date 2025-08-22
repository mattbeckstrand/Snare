import SwiftUI

struct ScenarioResultsView: View {
    let scenario: Scenario
    @ObservedObject private var scenarioService = ScenarioService.shared
    @Environment(\.dismiss) private var dismiss
    
    @State private var results: ScenarioResults?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showingFriendsResults = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                if isLoading {
                    ProgressView("Loading results...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let results = results {
                    resultsContent(results)
                } else {
                    Text("Failed to load results")
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle("Results")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Friends") {
                        showingFriendsResults = true
                    }
                    .disabled(results == nil)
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
        }
    }
    
    @ViewBuilder
    private func resultsContent(_ results: ScenarioResults) -> some View {
        ScrollView {
            LazyVStack(spacing: 20) {
                // Header
                VStack(alignment: .leading, spacing: 12) {
                    Text(results.scenario.title)
                        .font(.title2)
                        .fontWeight(.bold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    
                    HStack {
                        Text("\(results.rankedSubmissions.count) songs")
                        Text("•")
                        Text("\(results.totalVotes) votes")
                        
                        Spacer()
                        
                        if let userRank = results.userRank {
                            Text("You placed #\(userRank)")
                                .fontWeight(.medium)
                                .foregroundColor(.blue)
                        }
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
                .padding(.horizontal, 20)
                
                // Top 3 podium
                if results.rankedSubmissions.count >= 3 {
                    PodiumView(topThree: Array(results.rankedSubmissions.prefix(3)))
                        .padding(.horizontal, 20)
                }
                
                // Full rankings
                VStack(alignment: .leading, spacing: 16) {
                    Text("All Results")
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                    
                    ForEach(Array(results.rankedSubmissions.enumerated()), id: \.element.submission.id) { index, rankedSubmission in
                        ResultRow(
                            rankedSubmission: rankedSubmission,
                            isUserSubmission: rankedSubmission.submission.userId == AuthService.shared.session?.user.id.uuidString
                        )
                        .padding(.horizontal, 20)
                    }
                }
                
                // Playlist section
                if let playlist = results.playlist {
                    PlaylistSection(playlist: playlist)
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                }
            }
            .padding(.vertical, 20)
        }
    }
    
    private func loadResults() {
        isLoading = true
        errorMessage = nil
        
        Task {
            do {
                let loadedResults = try await scenarioService.fetchResults(for: scenario.id)
                
                await MainActor.run {
                    results = loadedResults
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}

struct PodiumView: View {
    let topThree: [RankedSubmission]
    
    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            // Second place (left)
            if topThree.count > 1 {
                PodiumPlace(
                    rankedSubmission: topThree[1],
                    height: 80,
                    color: .gray
                )
            }
            
            // First place (center)
            if !topThree.isEmpty {
                PodiumPlace(
                    rankedSubmission: topThree[0],
                    height: 100,
                    color: .yellow
                )
            }
            
            // Third place (right)
            if topThree.count > 2 {
                PodiumPlace(
                    rankedSubmission: topThree[2],
                    height: 60,
                    color: .orange
                )
            }
        }
        .padding(.vertical, 20)
    }
}

struct PodiumPlace: View {
    let rankedSubmission: RankedSubmission
    let height: CGFloat
    let color: Color
    
    var body: some View {
        VStack(spacing: 8) {
            // Album artwork
            AsyncImage(url: rankedSubmission.submission.song?.artworkURL) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(.systemGray5))
                    .overlay(
                        Image(systemName: "music.note")
                            .foregroundColor(.gray)
                    )
            }
            .frame(width: 60, height: 60)
            .clipShape(Circle())
            .overlay(
                Circle()
                    .stroke(color, lineWidth: 3)
            )
            
            // Song info
            VStack(spacing: 2) {
                Text(rankedSubmission.submission.song?.title ?? "Unknown")
                    .font(.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
                
                Text(rankedSubmission.submission.song?.artist ?? "Unknown")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 80)
            
            // Podium base
            VStack(spacing: 4) {
                Text("#\(rankedSubmission.rank)")
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                
                Text("\(rankedSubmission.voteCount) votes")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.8))
            }
            .frame(width: 80, height: height)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(color.gradient)
            )
        }
    }
}

struct ResultRow: View {
    let rankedSubmission: RankedSubmission
    let isUserSubmission: Bool
    
    var body: some View {
        HStack(spacing: 12) {
            // Rank
            Text("#\(rankedSubmission.rank)")
                .font(.headline)
                .fontWeight(.bold)
                .foregroundColor(rankColor)
                .frame(width: 30, alignment: .leading)
            
            // Album artwork
            AsyncImage(url: rankedSubmission.submission.song?.artworkURL) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(.systemGray5))
                    .overlay(
                        Image(systemName: "music.note")
                            .foregroundColor(.gray)
                            .font(.caption)
                    )
            }
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            
            // Song info
            VStack(alignment: .leading, spacing: 2) {
                Text(rankedSubmission.submission.song?.title ?? "Unknown")
                    .font(.body)
                    .fontWeight(isUserSubmission ? .semibold : .medium)
                    .lineLimit(1)
                    .foregroundColor(.primary)
                
                Text(rankedSubmission.submission.song?.artist ?? "Unknown")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            // Vote count and percentage
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(rankedSubmission.voteCount)")
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundColor(rankColor)
                
                Text("\(Int(rankedSubmission.percentage))%")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isUserSubmission ? Color.blue.opacity(0.1) : Color(.systemGray6))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(isUserSubmission ? Color.blue : Color.clear, lineWidth: 1)
                )
        )
    }
    
    private var rankColor: Color {
        switch rankedSubmission.rank {
        case 1: return .yellow
        case 2: return .gray
        case 3: return .orange
        default: return .primary
        }
    }
}

struct PlaylistSection: View {
    let playlist: ScenarioPlaylist
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Playlist Created")
                .font(.headline)
            
            HStack(spacing: 12) {
                Image(systemName: "music.note.list")
                    .font(.title2)
                    .foregroundColor(.blue)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(playlist.title)
                        .font(.body)
                        .fontWeight(.medium)
                    
                    Text("Top songs from this scenario")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Button("View Playlist") {
                    // TODO: Navigate to playlist view
                }
                .buttonStyle(ScenarioButtonStyle(color: .blue))
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemGray6))
            )
        }
    }
}

struct FriendsResultsView: View {
    let results: ScenarioResults
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            VStack {
                Text("Friends' Results")
                    .font(.title2)
                    .fontWeight(.bold)
                    .padding()
                
                Text("This feature will show what your friends submitted and their rankings")
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
                
                Spacer()
            }
            .navigationTitle("Friends")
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

#Preview {
    let sampleScenario = Scenario(
        id: UUID(),
        title: "Road Trip Anthem",
        description: "You're driving cross-country with your best friends.",
        createdAt: Date(),
        expiresAt: Date().addingTimeInterval(-3600), // Expired
        isActive: false
    )
    
    return ScenarioResultsView(scenario: sampleScenario)
}
