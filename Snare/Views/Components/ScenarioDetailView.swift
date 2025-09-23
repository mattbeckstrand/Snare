import SwiftUI

struct ScenarioDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let scenarioWithStats: ScenarioWithStats
    @State private var showingSubmissionSheet = false
    @State private var showingVotingView = false
    @State private var showingResultsView = false
    @State private var showingOwnerReview = false
    @State private var showDeleteConfirm = false
    @State private var isDeleting = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            NavigationView {
                ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Countdown / Status
                    HStack {
                        if scenarioWithStats.timeRemaining > 0 {
                            CountdownChip(timeRemaining: scenarioWithStats.timeRemaining)
                        } else {
                            Chip(text: "Results Available", color: AppColors.accent.opacity(0.15), foreground: AppColors.accent)
                        }
                        Spacer()
                    }

                    // Hero text
                    Text(scenarioWithStats.scenario.description)
                        .font(.title2.weight(.semibold))
                        .foregroundColor(.primary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)

                    // Optional metadata (title is non-optional; show when non-empty)
                    let title = scenarioWithStats.scenario.title
                    if !title.isEmpty {
                        Text(title)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }

                    // CTAs
                    VStack(spacing: 12) {
                        primaryCTA
                        secondaryCTA
                    }
                    .padding(.top, 8)

                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Scenario")
                        .font(.headline)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 12) {
                        if isOwner {
                            Menu {
                                Button(role: .destructive) {
                                    showDeleteConfirm = true
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .imageScale(.medium)
                            }
                        }
                        Button("Close") { dismiss() }
                    }
                }
            }
            // Floating Add Song button (owner/non-owner can submit if allowed)
            if scenarioWithStats.canSubmit {
                Button(action: {
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    #endif
                    showingSubmissionSheet = true
                }) {
                    Text("Add Song +")
                        .font(.headline.weight(.semibold))
                        .foregroundColor(.blue)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            Capsule()
                                .fill(Color.blue.opacity(0.12))
                        )
                }
                .buttonStyle(PlainButtonStyle())
                .padding(.trailing, 16)
                .padding(.bottom, 16)
            }
        }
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
        .confirmationDialog(
            "Delete Scenario?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                Task { await deleteScenarioIfOwner() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will permanently delete your scenario and its submissions.")
        }
    }

    // MARK: - CTAs
    private var primaryCTA: some View {
        let isUserPost = scenarioWithStats.scenario.type == .user
        let currentUserId = AuthService.shared.session?.user.id.uuidString.lowercased()
        let isOwner = currentUserId != nil && scenarioWithStats.scenario.ownerId?.lowercased() == currentUserId

        return Group {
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
                }
            } else if scenarioWithStats.canSubmit {
                EmptyView()
            } else if scenarioWithStats.canVote && scenarioWithStats.scenario.type != .user {
                Button("Vote & View Songs") {
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    #endif
                    showingVotingView = true
                }
                .buttonStyle(ScenarioButtonStyle(color: .blue))
            } else {
                Button("View Songs") {
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    #endif
                    showingVotingView = true
                }
                .buttonStyle(ScenarioButtonStyle(color: .gray))
            }
        }
    }

    private var secondaryCTA: some View {
        HStack(spacing: 12) {
            Label("Submissions: \(scenarioWithStats.submissionCount)", systemImage: "person.3")
                .font(.subheadline)
                .foregroundColor(.secondary)
            Spacer()
        }
    }

    // MARK: - Owner helpers
    private var isOwner: Bool {
        let currentUserId = AuthService.shared.session?.user.id.uuidString.lowercased()
        return currentUserId != nil && scenarioWithStats.scenario.ownerId?.lowercased() == currentUserId
    }

    private func deleteScenarioIfOwner() async {
        guard isOwner else { return }
        if isDeleting { return }
        isDeleting = true
        defer { isDeleting = false }
        do {
            #if canImport(UIKit)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            #endif
            try await ScenarioService.shared.deleteUserScenario(id: scenarioWithStats.scenario.id)
            await MainActor.run {
                dismiss()
            }
        } catch {
            print("[ScenarioDetailView] Failed to delete scenario: \(error)")
        }
    }
}


