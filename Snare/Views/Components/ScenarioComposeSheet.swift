import SwiftUI

struct ScenarioComposeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var scenarioService = ScenarioService.shared
    
    @State private var descriptionText: String = ""
    @State private var durationHours: Double = 24
    @State private var visibility: ScenarioVisibility = .friends
    @State private var isCreating = false
    @State private var errorMessage: String?
    
    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Prompt")) {
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $descriptionText)
                            .frame(minHeight: 120)
                        if descriptionText.isEmpty {
                            Text("Describe your scenario for friends to add songs…")
                                .foregroundColor(.secondary)
                                .padding(.top, 8)
                                .padding(.leading, 5)
                        }
                    }
                }
                // Duration is fixed at 24 hours and visibility is friends-only
                if let errorMessage = errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundColor(.red)
                    }
                }
            }
            .navigationTitle("New Scenario Post")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: createScenario) {
                        if isCreating { ProgressView() } else { Text("Post") }
                    }
                    .disabled(descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isCreating)
                }
            }
        }
    }
    
    private func createScenario() {
        guard !descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        isCreating = true
        errorMessage = nil
        Task {
            do {
                let scenario = try await scenarioService.createUserScenario(
                    description: descriptionText,
                    duration: 12 * 3600,
                    visibility: .friends
                )
                print("[ScenarioCompose] Created scenario post id=\(scenario.id)")
                await MainActor.run {
                    isCreating = false
                    dismiss()
                }
            } catch {
                print("[ScenarioCompose] ERROR create: \(error)")
                await MainActor.run {
                    isCreating = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}

#Preview {
    ScenarioComposeSheet()
}


