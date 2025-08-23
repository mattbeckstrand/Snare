import SwiftUI

struct AdminScenariosView: View {
    @StateObject private var scenarioService = ScenarioService.shared
    @State private var activeScenarios: [Scenario] = []
    @State private var recentScenarios: [Scenario] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    
    // New scenario form
    @State private var title: String = ""
    @State private var description: String = ""
    @State private var durationHours: Double = 24
    @State private var isCreating = false
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                // Top header closer to the top
                Text("Admin Dashboard")
                    .font(.largeTitle.bold())
                    .padding(.top, 0)
                // Create Scenario Section
                VStack(alignment: .leading, spacing: 12) {
                    Text("Create Scenario")
                        .font(.headline)
                    
                    TextField("Title", text: $title)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    
                    TextEditor(text: $description)
                        .frame(height: 100)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                        )
                        .padding(.top, 4)
                    
                    HStack {
                        Text("Duration")
                        Spacer()
                        Text("\(Int(durationHours))h")
                            .foregroundColor(.secondary)
                    }
                    Slider(value: $durationHours, in: 6...48, step: 1)
                    
                    Button(action: createScenario) {
                        HStack {
                            if isCreating { ProgressView().scaleEffect(0.8) }
                            Text(isCreating ? "Creating…" : "Create Scenario")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 12).fill((!title.isEmpty && !description.isEmpty && !isCreating) ? Color.blue : Color.gray))
                        .foregroundColor(.white)
                    }
                    .disabled(title.isEmpty || description.isEmpty || isCreating)
                }
                .padding()
                .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemBackground)))
                
                // Active Scenarios
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Active Scenarios")
                            .font(.headline)
                        Spacer()
                        Button("Refresh", action: loadData)
                    }
                    
                    if isLoading {
                        ProgressView("Loading…")
                    } else if activeScenarios.isEmpty {
                        Text("No active scenarios")
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(activeScenarios, id: \.id) { s in
                            ScenarioAdminRow(scenario: s, onEnd: { endScenarioNow(s) }, onDeactivate: { deactivateScenario(s) })
                        }
                    }
                }
                
                // Recent Scenarios
                VStack(alignment: .leading, spacing: 12) {
                    Text("Recent Scenarios")
                        .font(.headline)
                    if recentScenarios.isEmpty {
                        Text("No recent scenarios")
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(recentScenarios, id: \.id) { s in
                            ScenarioAdminRow(scenario: s, onEnd: { endScenarioNow(s) }, onDeactivate: { deactivateScenario(s) })
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom)
        }
        .onAppear(perform: loadData)
        .navigationTitle("Admin Dashboard")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Error", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage ?? "") }
    }
    
    private func loadData() {
        isLoading = true
        Task {
            do {
                async let active = scenarioService.fetchActiveScenarios()
                async let recent = scenarioService.fetchRecentScenarios(limit: 20)
                let (a, r) = try await (active, recent)
                await MainActor.run {
                    self.activeScenarios = a
                    self.recentScenarios = r
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }
    
    private func createScenario() {
        guard !title.isEmpty && !description.isEmpty else { return }
        isCreating = true
        Task {
            do {
                try await scenarioService.createScenario(title: title, description: description, duration: durationHours * 3600)
                await MainActor.run {
                    title = ""
                    description = ""
                    isCreating = false
                }
                loadData()
            } catch {
                await MainActor.run {
                    isCreating = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
    
    private func endScenarioNow(_ scenario: Scenario) {
        Task {
            do {
                try await scenarioService.endScenarioNow(id: scenario.id)
                loadData()
            } catch { await MainActor.run { errorMessage = error.localizedDescription } }
        }
    }
    
    private func deactivateScenario(_ scenario: Scenario) {
        Task {
            do {
                try await scenarioService.deactivateScenario(id: scenario.id)
                loadData()
            } catch { await MainActor.run { errorMessage = error.localizedDescription } }
        }
    }
}

private struct ScenarioAdminRow: View {
    let scenario: Scenario
    let onEnd: () -> Void
    let onDeactivate: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(scenario.title)
                    .font(.body.weight(.semibold))
                Spacer()
                if Date() < scenario.expiresAt { Text("Active").font(.caption).foregroundColor(.green) }
                else { Text("Ended").font(.caption).foregroundColor(.secondary) }
            }
            Text(scenario.description)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(3)
            HStack(spacing: 12) {
                Text("Created: \(scenario.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Text("Expires: \(scenario.expiresAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            HStack(spacing: 8) {
                Button("End Now", action: onEnd)
                    .buttonStyle(.bordered)
                Button("Deactivate", action: onDeactivate)
                    .buttonStyle(.bordered)
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
    }
}

#Preview {
    NavigationView { AdminScenariosView() }
}


