import SwiftUI

struct ScenarioCard: View {
    let scenarioWithStats: ScenarioWithStats
    var onViewResults: ((Scenario) -> Void)? = nil
    @ObservedObject private var scenarioService = ScenarioService.shared
    
    @State private var showingSubmissionSheet = false
    @State private var showingVotingView = false
    @State private var showingResultsView = false
    @State private var recentSubmitters: [Profile] = []
    @State private var isLoadingSubmitters = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Decorative top bar (subtle gradient)
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color.blue.opacity(0.7), Color.purple.opacity(0.7)], startPoint: .leading, endPoint: .trailing))
                .frame(height: 6)
                .padding(.top, 8)

            // Header
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    Text(scenarioWithStats.isExpired ? "Recent Scenario" : "Today's Scenario")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(.secondary)
                    Spacer()
                    if scenarioWithStats.timeRemaining > 0 {
                        CountdownChip(timeRemaining: scenarioWithStats.timeRemaining)
                    } else {
                        Chip(text: "Results Available", color: .green.opacity(0.15), foreground: .green)
                    }
                }

                Text(scenarioWithStats.scenario.title)
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .foregroundColor(.primary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .onAppear {
                        print("[Scenario][ScenarioCard] Appeared with id=\(scenarioWithStats.scenario.id) title='\(scenarioWithStats.scenario.title)' expired=\(scenarioWithStats.isExpired) submissionCount=\(scenarioWithStats.submissionCount) timeRemaining=\(Int(scenarioWithStats.timeRemaining))s")
                    }

                Text(scenarioWithStats.scenario.description)
                    .font(.body)
                    .foregroundColor(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Participation + avatars
            HStack(spacing: 10) {
                StatLine(icon: "music.note", text: "\(scenarioWithStats.submissionCount) submitted today")
                if !recentSubmitters.isEmpty {
                    AvatarStack(profiles: recentSubmitters)
                }
                Spacer()
            }

            // Primary CTA
            actionButton
                .padding(.top, 4)
                .padding(.bottom, 20)
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemBackground))
                .shadow(color: .black.opacity(0.08), radius: 10, x: 0, y: 6)
        )
        .sheet(isPresented: $showingSubmissionSheet) {
            ScenarioSubmissionSheet(scenario: scenarioWithStats.scenario)
        }
        .sheet(isPresented: $showingVotingView) {
            ScenarioVotingView(scenario: scenarioWithStats.scenario)
        }
        .sheet(isPresented: $showingResultsView) {
            ScenarioResultsView(scenario: scenarioWithStats.scenario)
        }
        .task {
            print("[Scenario][ScenarioCard] loadRecentSubmitters starting...")
            await loadRecentSubmitters()
            print("[Scenario][ScenarioCard] loadRecentSubmitters finished. recentSubmitters=\(recentSubmitters.count)")
        }
    }

    private func loadRecentSubmitters() async {
        guard !isLoadingSubmitters else { return }
        isLoadingSubmitters = true
        defer { isLoadingSubmitters = false }
        do {
            // Pull recent submissions and extract up to 5 unique profiles
            let items = try await scenarioService.fetchSubmissions(for: scenarioWithStats.scenario.id)
            var seen: Set<String> = []
            var result: [Profile] = []
            for submission in items {
                for s in submission.submitters {
                    if let u = s.user, !seen.contains(u.id) {
                        seen.insert(u.id)
                        result.append(u)
                        if result.count >= 5 { break }
                    }
                }
                if result.count >= 5 { break }
            }
            await MainActor.run { self.recentSubmitters = result }
        } catch {
            // Silent fail; avatars are a nice-to-have
        }
    }
    
    @ViewBuilder
    private var actionButton: some View {
        if scenarioWithStats.isExpired {
            Button("🏆 View Results") { openResults() }
            .buttonStyle(ScenarioButtonStyle(color: .green))
            .contentShape(Rectangle())
            .highPriorityGesture(
                TapGesture().onEnded { openResults() }
            )
        } else if scenarioWithStats.canSubmit {
            Button("Submit Song") {
                showingSubmissionSheet = true
                print("[Scenario][ScenarioCard] Submit tapped")
            }
            .buttonStyle(ScenarioButtonStyle(color: .blue))
        } else if scenarioWithStats.canVote {
            Button("Vote & View Songs") {
                showingVotingView = true
                print("[Scenario][ScenarioCard] Vote tapped")
            }
            .buttonStyle(ScenarioButtonStyle(color: .blue))
        } else {
            Button("View Songs") {
                showingVotingView = true
                print("[Scenario][ScenarioCard] View Songs tapped")
            }
            .buttonStyle(ScenarioButtonStyle(color: .gray))
        }
    }
}

private extension ScenarioCard {
    func openResults() {
        if let onViewResults = onViewResults {
            onViewResults(scenarioWithStats.scenario)
        } else {
            showingResultsView = true
        }
    }
}

// MARK: - Subviews (first-pass redesign)

struct ScenarioCardSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color.gray.opacity(0.2), Color.gray.opacity(0.15)], startPoint: .leading, endPoint: .trailing))
                .frame(height: 6)
                .padding(.top, 8)
            VStack(alignment: .leading, spacing: 10) {
                HStack { 
                    skeleton(width: 120, height: 12)
                    Spacer()
                    skeleton(width: 90, height: 20).clipShape(RoundedRectangle(cornerRadius: 10))
                }
                skeleton(width: 220, height: 22)
                skeleton(height: 14)
                skeleton(height: 14)
            }
            HStack { skeleton(width: 160, height: 12); Spacer(); }
            skeleton(height: 40).clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemBackground))
                .shadow(color: .black.opacity(0.08), radius: 10, x: 0, y: 6)
        )
    }
    private func skeleton(width: CGFloat? = nil, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Color.gray.opacity(0.15))
            .frame(
                width: width,
                height: height
            )
            .frame(maxWidth: width == nil ? .infinity : nil)
            .redacted(reason: .placeholder)
    }
}

private struct StatLine: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.caption).foregroundColor(.secondary)
            Text(text).font(.caption).foregroundColor(.secondary)
        }
    }
}

private struct Chip: View {
    let text: String
    let color: Color
    let foreground: Color
    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundColor(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 10).fill(color))
    }
}

private struct CountdownChip: View {
    let timeRemaining: TimeInterval
    private var timeText: String {
        let hours = Int(timeRemaining) / 3600
        let minutes = (Int(timeRemaining) % 3600) / 60
        if hours > 0 { return "\(hours)h \(minutes)m left" }
        if minutes > 0 { return "\(minutes)m left" }
        return "Ending soon"
    }
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "clock").font(.caption2)
            Text(timeText).font(.caption).fontWeight(.medium)
        }
        .foregroundColor(.orange)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.12)))
    }
}

private struct AvatarStack: View {
    let profiles: [Profile]
    let size: CGFloat = 18
    var body: some View {
        HStack(spacing: -6) {
            ForEach(Array(profiles.prefix(5).enumerated()), id: \.offset) { _, p in
                if let url = p.avatar_url, let u = URL(string: url) {
                    AsyncImage(url: u) { img in
                        img.resizable().scaledToFill()
                    } placeholder: {
                        Circle().fill(Color.gray.opacity(0.2))
                    }
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 1))
                } else {
                    Circle().fill(Color.gray.opacity(0.2)).frame(width: size, height: size)
                }
            }
        }
    }
}

struct CountdownTimer: View {
    let timeRemaining: TimeInterval
    
    private var timeText: String {
        let hours = Int(timeRemaining) / 3600
        let minutes = (Int(timeRemaining) % 3600) / 60
        
        if hours > 0 {
            return "\(hours)h \(minutes)m left"
        } else if minutes > 0 {
            return "\(minutes)m left"
        } else {
            return "Ending soon"
        }
    }
    
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "clock")
                .font(.caption2)
            
            Text(timeText)
                .font(.caption)
        }
        .foregroundColor(.orange)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.orange.opacity(0.1))
        )
    }
}

struct ScenarioButtonStyle: ButtonStyle {
    let color: Color
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, design: .rounded, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(color)
                    .opacity(configuration.isPressed ? 0.8 : 1.0)
            )
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}

#Preview {
    let sampleScenario = Scenario(
        id: UUID(),
        title: "Road Trip Anthem",
        description: "You're driving cross-country with your best friends. The sun is setting, windows are down, and you need the perfect song to capture this moment of freedom.",
        createdAt: Date(),
        expiresAt: Date().addingTimeInterval(3600 * 8), // 8 hours from now
        isActive: true
    )
    
    let sampleStats = ScenarioWithStats(
        scenario: sampleScenario,
        submissionCount: 47,
        userHasSubmitted: false,
        userSubmission: nil,
        timeRemaining: 3600 * 8 // 8 hours
    )
    
    return ScenarioCard(scenarioWithStats: sampleStats)
        .padding()
        .background(Color(.systemGroupedBackground))
}
