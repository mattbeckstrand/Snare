import SwiftUI

// MARK: - All Scenarios View (extracted from DiscoverView)
struct AllScenariosView: View {
    @ObservedObject private var scenarioService = ScenarioService.shared
    @Environment(\.dismiss) private var dismiss
    @State private var allScenarios: [ScenarioWithStats] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var selectedScenarioForResults: Scenario?
    @State private var selectedScenarioForSubmission: Scenario?
    @State private var selectedScenarioForVoting: Scenario?
    @State private var selectedScenarioForOwnerReview: Scenario?
    
    var body: some View {
        NavigationStack {
            ZStack {
                AppColors.background.ignoresSafeArea(edges: .top)
                
                if isLoading {
                    VStack {
                        ProgressView("Loading scenarios...")
                            .padding()
                    }
                } else if let errorMessage = errorMessage {
                    VStack(spacing: 16) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.largeTitle)
                            .foregroundColor(.orange)
                        Text("Error")
                            .font(.headline)
                        Text(errorMessage)
                            .font(.body)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Try Again") {
                            loadAllScenarios()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 20) {
                            ForEach(allScenarios, id: \.scenario.id) { scenarioWithStats in
                                AllScenariosCard(
                                    scenarioWithStats: scenarioWithStats,
                                    onViewResults: { scenario in
                                        selectedScenarioForResults = scenario
                                    },
                                    onSubmitSong: { scenario in
                                        selectedScenarioForSubmission = scenario
                                    },
                                    onVoteSongs: { scenario in
                                        selectedScenarioForResults = scenario
                                    },
                                    onPickWinner: { scenario in
                                        selectedScenarioForOwnerReview = scenario
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                    }
                }
            }
            .navigationTitle("Scenarios")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .sheet(item: $selectedScenarioForResults) { scenario in
            ScenarioResultsView(scenario: scenario)
        }
        .sheet(item: $selectedScenarioForSubmission) { scenario in
            ScenarioSubmissionSheet(scenario: scenario)
        }
        .sheet(item: $selectedScenarioForVoting) { scenario in
            ScenarioSubmissionsView(scenario: scenario)
        }
        .sheet(item: $selectedScenarioForOwnerReview) { scenario in
            ScenarioOwnerReviewView(scenario: scenario)
        }
        .onAppear {
            loadAllScenarios()
        }
    }
    
    private func loadAllScenarios() {
        Task {
            isLoading = true
            errorMessage = nil
            
            do {
                // Fetch more scenarios with a larger limit and window
                let scenarios = try await scenarioService.fetchScenarioTimeline(limit: 20, windowDays: 30)
                await MainActor.run {
                    allScenarios = scenarios
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = "Failed to load scenarios: \(error.localizedDescription)"
                    isLoading = false
                }
            }
        }
    }
}


