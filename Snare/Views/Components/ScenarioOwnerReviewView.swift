import SwiftUI

struct ScenarioOwnerReviewView: View {
    let scenario: Scenario
    @ObservedObject private var scenarioService = ScenarioService.shared
    @Environment(\.dismiss) private var dismiss

    @State private var submissions: [SubmissionWithSong] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var selectedSubmissionId: UUID?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading submissions…")
                } else if let errorMessage = errorMessage {
                    VStack(spacing: 12) {
                        Text(errorMessage).foregroundColor(.red)
                        Button("Retry") { loadSubmissions() }
                    }
                } else if submissions.isEmpty {
                    Text("No submissions yet").foregroundColor(.secondary)
                } else {
                    List(Array(submissions.enumerated()), id: \.offset) { pair in
                        let item = pair.element
                        let primaryId = item.primarySubmission?.id
                        HStack(spacing: 12) {
                            ArtworkView(item: .song(item.song))
                                .frame(width: 50, height: 50)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.song.title).font(.body).fontWeight(.medium)
                                Text(item.song.artist).font(.caption).foregroundColor(.secondary)
                                if item.submitterCount > 1 {
                                    Text("\(item.submitterCount) people picked this").font(.caption2).foregroundColor(.secondary)
                                }
                            }
                            Spacer()
                            if selectedSubmissionId == primaryId {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { selectedSubmissionId = primaryId }
                    }
                    .listStyle(PlainListStyle())
                }
            }
            .navigationTitle("Pick Winner")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: saveWinner) {
                        if isSaving { ProgressView() } else { Text("Save") }
                    }
                    .disabled(selectedSubmissionId == nil || isSaving)
                }
            }
        }
        .onAppear { loadSubmissions() }
    }

    private func loadSubmissions() {
        isLoading = true
        errorMessage = nil
        Task {
            do {
                let details = try await scenarioService.fetchScenarioDetails(scenarioId: scenario.id)
                let items = details.submissions
                await MainActor.run {
                    self.submissions = items
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.isLoading = false
                }
            }
        }
    }

    private func saveWinner() {
        guard let submissionId = selectedSubmissionId else { return }
        isSaving = true
        Task {
            do {
                try await scenarioService.selectWinner(scenarioId: scenario.id, submissionId: submissionId)
                await MainActor.run {
                    isSaving = false
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}

#Preview {
    let sample = Scenario(
        id: UUID(),
        title: "Scenario Post",
        description: "Best rainy day song",
        createdAt: Date(),
        expiresAt: Date(),
        isActive: true,
        type: .user,
        ownerId: UUID().uuidString,
        visibility: .friends,
        winnerSubmissionId: nil
    )
    return ScenarioOwnerReviewView(scenario: sample)
}
