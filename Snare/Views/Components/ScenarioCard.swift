import SwiftUI

struct ScenarioCard: View {
    let scenarioWithStats: ScenarioWithStats
    var onViewResults: ((Scenario) -> Void)? = nil
    var onOwnerTapped: ((String) -> Void)? = nil
    var showCTA: Bool = true
    var emphasizeText: Bool = false
    var compact: Bool = false
    var fixedHeight: CGFloat? = nil
    @ObservedObject private var scenarioService = ScenarioService.shared
    
    @State private var showingSubmissionSheet = false
    @State private var showingVotingView = false
    @State private var showingResultsView = false
    @State private var showingOwnerReview = false
    @State private var recentSubmitters: [Profile] = []
    @State private var isLoadingSubmitters = false
    // Visual interaction state
    @State private var isPressingCard = false
    @State private var animateBorder = false
    // Owner profile state
    @State private var ownerProfile: Profile? = nil
    @State private var isLoadingOwner = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 10) {
            // Header
            VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                HStack(alignment: .center, spacing: 6) {
                    OwnerInlineInfo(profile: ownerProfile) {
                        if let id = scenarioWithStats.scenario.ownerId {
                            onOwnerTapped?(id)
                        }
                    }
                    Spacer()
                    if scenarioWithStats.timeRemaining > 0 {
                        CountdownChip(timeRemaining: scenarioWithStats.timeRemaining)
                    } else {
                        Chip(text: "Results Available", color: AppColors.accent.opacity(0.15), foreground: AppColors.accent)
                    }
                }

                Text(scenarioWithStats.scenario.description)
                    .font(
                        emphasizeText
                        ? .system(size: 18, weight: .semibold, design: .serif)
                        : .system(size: 16, weight: .semibold, design: .serif)
                    )
                    .foregroundColor(.primary)
                    .lineSpacing(compact ? 0 : 2)
                    .lineLimit(3)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: compact ? 72 : (emphasizeText ? 84 : 72), alignment: .topLeading)
            }

            // Participation avatars only (removed submissions count)
            if !compact && !recentSubmitters.isEmpty {
                HStack(spacing: 10) {
                    AvatarStack(profiles: recentSubmitters)
                    Spacer()
                }
            }

            // Primary CTA
            if showCTA {
                actionButton
                    .padding(.top, 4)
                    .padding(.bottom, 16)
            }
        }
        .padding(.vertical, compact ? 8 : 12)
        .padding(.horizontal, compact ? 12 : 12)
        .frame(height: fixedHeight)
        .background(
            GlassCardBackground(cornerRadius: 16, animateBorder: animateBorder)
        )
        .contentShape(Rectangle())
        .overlay(alignment: .bottomTrailing) {
            // Add Song button for compact cards in carousel
            if compact && !scenarioWithStats.isExpired && scenarioWithStats.canSubmit {
                Button(action: {
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    #endif
                    showingSubmissionSheet = true
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.caption.weight(.semibold))
                        Text("Add Song")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundColor(.blue)
                }
                .buttonStyle(PlainButtonStyle())
                .padding(10)
            }
            // Original button for non-compact cards
            else if !compact && !showCTA && !scenarioWithStats.isExpired && scenarioWithStats.canSubmit {
                Button(action: {
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    #endif
                    showingSubmissionSheet = true
                }) {
                    HStack(spacing: 3) {
                        Image(systemName: "plus")
                            .font(.caption2)
                        Text("Add Song")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundColor(.blue)
                }
                .buttonStyle(PlainButtonStyle())
                .padding(8)
            }
        }
        .onTapGesture {
            #if canImport(UIKit)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            #endif
            showingResultsView = false
            showingSubmissionSheet = false
            showingVotingView = false
            showingOwnerReview = false
            if scenarioWithStats.isExpired {
                showingResultsView = true
            } else {
                showingDetail = true
            }
        }
        .scaleEffect(isPressingCard ? 0.995 : 1.0)
        .rotation3DEffect(.degrees(isPressingCard ? 2.0 : 0.0), axis: (x: 1.0, y: 0.6, z: 0.0))
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: isPressingCard)
        .onLongPressGesture(minimumDuration: 0.001, maximumDistance: 50, pressing: { pressing in
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                isPressingCard = pressing
            }
        }, perform: {})
        .onAppear { }
        .sheet(isPresented: $showingSubmissionSheet) {
            ScenarioSubmissionSheet(scenario: scenarioWithStats.scenario)
        }
        .sheet(isPresented: $showingVotingView) {
            ScenarioSubmissionsView(scenario: scenarioWithStats.scenario)
        }
        .sheet(isPresented: $showingResultsView) {
            ScenarioResultsView(scenario: scenarioWithStats.scenario)
        }
        .sheet(isPresented: $showingOwnerReview) {
            ScenarioOwnerReviewView(scenario: scenarioWithStats.scenario)
        }
        .sheet(isPresented: $showingDetail) {
            ScenarioDetailView(scenarioWithStats: scenarioWithStats)
        }
        .task {
            print("[Scenario][ScenarioCard] loadRecentSubmitters starting...")
            await loadRecentSubmitters()
            print("[Scenario][ScenarioCard] loadRecentSubmitters finished. recentSubmitters=\(recentSubmitters.count)")
            await loadOwnerProfileIfNeeded()
        }
        // Do not auto-open voting; UI updates just flip CTA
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
        let isUserPost = scenarioWithStats.scenario.type == .user
        let currentUserId = AuthService.shared.session?.user.id.uuidString.lowercased()
        let isOwner = currentUserId != nil && scenarioWithStats.scenario.ownerId?.lowercased() == currentUserId

        if scenarioWithStats.isExpired {
            if isUserPost, isOwner, scenarioWithStats.scenario.winnerSubmissionId == nil {
                Button("Pick Winner") {
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    #endif
                    showingOwnerReview = true
                }
                .buttonStyle(ScenarioButtonStyle(color: AppColors.accent))
            } else {
                Button("View Results") {
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    #endif
                    showingResultsView = true
                }
                .buttonStyle(ScenarioButtonStyle(color: AppColors.accent))
                .contentShape(Rectangle())
                .highPriorityGesture(
                    TapGesture().onEnded { showingResultsView = true }
                )
            }
        } else if scenarioWithStats.canSubmit {
            Button("Submit Song") {
                #if canImport(UIKit)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                #endif
                showingSubmissionSheet = true
                print("[Scenario][ScenarioCard] Submit tapped")
            }
            .buttonStyle(ScenarioButtonStyle(color: .black, textColor: .gray))
        } else if scenarioWithStats.userHasSubmitted {
            Button("View Songs") {
                #if canImport(UIKit)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                #endif
                showingVotingView = true
                print("[Scenario][ScenarioCard] View Songs tapped")
            }
            .buttonStyle(ScenarioButtonStyle(color: .blue))
        } else {
            Button("View Songs") {
                #if canImport(UIKit)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                #endif
                showingVotingView = true
                print("[Scenario][ScenarioCard] View Songs tapped")
            }
            .buttonStyle(ScenarioButtonStyle(color: .gray))
        }
    }
    @State private var showingDetail = false
}

private extension ScenarioCard {
    func openResults() {
        if let onViewResults = onViewResults {
            onViewResults(scenarioWithStats.scenario)
        } else {
            showingResultsView = true
        }
    }
    
    func loadOwnerProfileIfNeeded() async {
        guard !isLoadingOwner else { return }
        let scenario = scenarioWithStats.scenario
        guard scenario.type == .user, let ownerId = scenario.ownerId, !ownerId.isEmpty else { return }
        isLoadingOwner = true
        defer { isLoadingOwner = false }
        do {
            let profile = try await ProfileService.shared.fetchUserProfile(userId: ownerId)
            await MainActor.run { self.ownerProfile = profile }
        } catch {
            // Silently ignore; profile is decorative for the card
            print("[ScenarioCard] Failed to load owner profile: \(error)")
        }
    }
}

// MARK: - Subviews (first-pass redesign)

// Frosted glass card with animated gradient border and soft glow
private struct GlassCardBackground: View {
    let cornerRadius: CGFloat
    let animateBorder: Bool
    @State private var animate = false
    
    var body: some View {
        ZStack {
            // Subtle glow behind the card
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.06), Color.white.opacity(0.02)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .blur(radius: 8)
                .opacity(0.25)
            
            // Frosted glass surface
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.white.opacity(0.04))
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
                .overlay(
                    // Soft internal highlight
                    LinearGradient(
                        colors: [Color.white.opacity(0.12), Color.clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                )
                .overlay(
                    // Animated gradient border
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.45),
                                    Color.white.opacity(0.15)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                        .opacity(0.7)
                )
                // Keep shadows extremely subtle for a lighter glass look
                .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 6)
        }
        .onAppear { }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

// Inline owner info: avatar + display name (top-right)
private struct OwnerInlineInfo: View {
    let profile: Profile?
    var onTap: (() -> Void)? = nil
    
    var body: some View {
        Group {
            if let profile = profile {
                Button(action: { onTap?() }) {
                    HStack(spacing: 8) {
                        ProfileAvatar(avatarUrl: profile.avatar_url, size: 24)
                        Text(profile.displayName ?? profile.username ?? "")
                            .appTextStyle(.secondary)
                            .lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PlainButtonStyle())
                // Removed chip background and stroke for cleaner look on glass
            }
        }
    }
}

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
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.secondarySystemBackground))
                LinearGradient(colors: [Color.indigo.opacity(0.9), Color.blue.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                    .frame(width: 3)
                    .clipShape(RoundedRectangle(cornerRadius: 1))
                    .padding(.vertical, 10)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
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
            Text(text).appTextStyle(.caption).foregroundColor(.secondary)
        }
    }
}

struct Chip: View {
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

struct CountdownChip: View {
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
        .foregroundColor(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.12)))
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
    var textColor: Color = .white
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .appTextStyle(.body)
            .fontWeight(.semibold)
            .foregroundColor(textColor)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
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
        isActive: true,
        type: .user,
        ownerId: nil,
        visibility: .public,
        winnerSubmissionId: nil
    )
    
    let sampleStats = ScenarioWithStats(
        scenario: sampleScenario,
        submissionCount: 47,
        userHasSubmitted: false,
        userSubmission: nil,
        timeRemaining: 3600 * 8 // 8 hours
    )
    
    ScenarioCard(scenarioWithStats: sampleStats, compact: true)
        .padding()
        .background(Color(.systemGroupedBackground))
}
