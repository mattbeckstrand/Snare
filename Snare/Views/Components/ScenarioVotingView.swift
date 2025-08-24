import SwiftUI

struct ScenarioVotingView: View {
    let scenario: Scenario
    @ObservedObject private var scenarioService = ScenarioService.shared
    @Environment(\.dismiss) private var dismiss
    
    @State private var submissions: [SubmissionWithSong] = []
    @State private var selectedSubmissions: Set<UUID> = []
    @State private var userSubmissionId: UUID? = nil
    @State private var isLoading = true
    @State private var isSubmittingVotes = false
    @State private var errorMessage: String?
    @State private var showSelfVoteNotice = false
    
    private let maxVotes = 2
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Header
                VStack(alignment: .leading, spacing: 12) {
                    Text(scenario.title)
                        .font(.title2)
                        .fontWeight(.bold)
                    
                    Text("Vote for up to \(maxVotes) songs that best fit this scenario")
                        .font(.body)
                        .foregroundColor(.secondary)
                    
                    // Vote counter
                    HStack {
                        // Exclude own submission from the displayed count as a safety UX measure
                        let effectiveSelections = selectedSubmissions.filter { $0 != userSubmissionId }
                        Text("Votes: \(effectiveSelections.count)/\(maxVotes)")
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundColor(effectiveSelections.count == maxVotes ? .green : .blue)
                        
                        Spacer()
                        
                        Text("\(submissions.count) songs submitted")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    if userSubmissionId != nil {
                        Text("You can’t vote for your own song")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .background(Color(.systemBackground))
                
                Divider()
                
                // Submissions list
                if isLoading {
                    ProgressView("Loading submissions...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if submissions.isEmpty {
                    Text("No submissions yet")
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(submissions, id: \.song.id) { submission in
                            SubmissionVoteRow(
                                submission: submission,
                                isSelected: selectedSubmissions.contains(submission.primarySubmission.id),
                                onToggle: { toggleVote(for: submission.primarySubmission.id) },
                                isDisabled: submission.primarySubmission.id == userSubmissionId,
                                onDisabledTap: {
                                    // Friendly feedback when trying to vote for your own song
                                    #if canImport(UIKit)
                                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                                    #endif
                                    errorMessage = "You can’t vote for your own song"
                                    showSelfVoteNotice = true
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                        showSelfVoteNotice = false
                                        errorMessage = nil
                                    }
                                }
                            )
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                        }
                    }
                    .listStyle(PlainListStyle())
                }
                
                // Error message
                if let errorMessage = errorMessage, showSelfVoteNotice {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundColor(.red)
                        .padding(.horizontal, 20)
                        .multilineTextAlignment(.center)
                }
                
                // Submit votes button
                if !isLoading && !submissions.isEmpty {
                    Button(action: submitVotes) {
                        HStack {
                            if isSubmittingVotes {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(0.8)
                            } else {
                                Image(systemName: "checkmark.circle.fill")
                            }
                            
                            Text(isSubmittingVotes ? "Submitting..." : "Submit Votes")
                                .fontWeight(.medium)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(selectedSubmissions.isEmpty ? Color.gray : AppColors.accent)
                        )
                        .foregroundColor(.white)
                    }
                    .disabled(selectedSubmissions.isEmpty || isSubmittingVotes)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
            }
            .navigationTitle("Vote for Songs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            loadSubmissions()
        }
    }
    
    private func toggleVote(for submissionId: UUID) {
        print("[ScenarioVotingView] toggleVote submissionId=\(submissionId)")
        if selectedSubmissions.contains(submissionId) {
            selectedSubmissions.remove(submissionId)
            print("[ScenarioVotingView] Deselected -> \(selectedSubmissions)")
        } else if selectedSubmissions.count < maxVotes {
            selectedSubmissions.insert(submissionId)
            print("[ScenarioVotingView] Selected -> \(selectedSubmissions)")
        }
    }
    
    private func loadSubmissions() {
        print("[ScenarioVotingView] Loading submissions for scenario: \(scenario.id)")
        isLoading = true
        errorMessage = nil
        
        Task {
            do {
                print("[ScenarioVotingView] Calling fetchSubmissions...")
                let loadedSubmissions = try await scenarioService.fetchSubmissions(for: scenario.id)
                print("[ScenarioVotingView] Received \(loadedSubmissions.count) submissions")
                
                await MainActor.run {
                    submissions = loadedSubmissions
                    isLoading = false
                    // Determine user's own submission id so we can disable it
                    if let userId = AuthService.shared.session?.user.id.uuidString {
                        let target = userId.lowercased()
                        userSubmissionId = loadedSubmissions.first { submission in
                            submission.submitters.contains(where: { $0.userId.lowercased() == target })
                        }?.primarySubmission.id
                        print("[ScenarioVotingView] Resolved userSubmissionId=\(String(describing: userSubmissionId)) for userId=\(userId))")
                    }
                    print("[ScenarioVotingView] Updated UI with \(submissions.count) submissions")
                }
                // Fetch already-cast votes for this scenario and mark selections
                do {
                    let ids = try await ScenarioService.shared.fetchUserVotes(scenarioId: scenario.id)
                    await MainActor.run {
                        var preselected = Set(ids)
                        if let own = userSubmissionId { preselected.remove(own) }
                        self.selectedSubmissions = preselected
                        print("[ScenarioVotingView] Preselected votes from server: \(ids)")
                    }
                } catch {
                    print("[ScenarioVotingView] fetchUserVotes failed: \(error)")
                }
            } catch {
                print("[ScenarioVotingView] ERROR loading submissions: \(error)")
                await MainActor.run {
                    isLoading = false
                    errorMessage = "Failed to load submissions: \(error.localizedDescription)"
                }
            }
        }
    }
    
    private func submitVotes() {
        guard !selectedSubmissions.isEmpty else { return }
        
        isSubmittingVotes = true
        errorMessage = nil
        
        Task {
            do {
                print("[ScenarioVotingView] Submitting votes: \(Array(selectedSubmissions)) for scenario=\(scenario.id)")
                try await scenarioService.submitVotes(
                    scenarioId: scenario.id,
                    submissionIds: Array(selectedSubmissions)
                )
                // Confirm something was actually recorded (avoid false success on self-vote)
                let serverIds = try await scenarioService.fetchUserVotes(scenarioId: scenario.id)
                await MainActor.run {
                    isSubmittingVotes = false
                    if serverIds.isEmpty {
                        // If user only selected their own submission, warn instead of dismiss
                        let onlyOwn = !selectedSubmissions.isEmpty && selectedSubmissions.allSatisfy { $0 == userSubmissionId }
                        if onlyOwn {
                            #if canImport(UIKit)
                            UINotificationFeedbackGenerator().notificationOccurred(.warning)
                            #endif
                            errorMessage = "You can’t vote for your own song"
                            showSelfVoteNotice = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                showSelfVoteNotice = false
                                errorMessage = nil
                            }
                            print("[ScenarioVotingView] No votes recorded (self-vote filtered). Showing warning.")
                            return
                        }
                    }
                    dismiss()
                    print("[ScenarioVotingView] Submit votes completed; server stored: \(serverIds)")
                }
            } catch {
                print("[ScenarioVotingView] ERROR submit votes: \(error)")
                await MainActor.run {
                    isSubmittingVotes = false
                    errorMessage = "Failed to submit votes: \(error.localizedDescription)"
                }
            }
        }
    }
}

struct SubmissionVoteRow: View {
    let submission: SubmissionWithSong
    let isSelected: Bool
    let onToggle: () -> Void
    var isDisabled: Bool = false
    var onDisabledTap: (() -> Void)? = nil
    
    var body: some View {
        Button(action: {
            if isDisabled { onDisabledTap?() } else { onToggle() }
        }) {
            HStack(spacing: 12) {
                // Album artwork
                AsyncImage(url: submission.song.artworkURL) { image in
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
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                
                // Song info
                VStack(alignment: .leading, spacing: 4) {
                    Text(submission.song.title)
                        .font(.body)
                        .fontWeight(.medium)
                        .lineLimit(2)
                        .foregroundColor(.primary)
                    
                    Text(submission.song.artist)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    if isDisabled {
                        Text("Your submission")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    
                    // Show submitter count if multiple people picked the same song
                    if submission.submitterCount > 1 {
                        HStack(spacing: 4) {
                            Image(systemName: "person.2.fill")
                                .font(.caption2)
                            
                            Text("\(submission.submitterCount) people picked this")
                                .font(.caption2)
                        }
                        .foregroundColor(.blue)
                    }
                }
                
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemGray6))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(isSelected ? AppColors.accent : Color.clear, lineWidth: 2)
                )
        )
    }
}

#Preview {
    let sampleScenario = Scenario(
        id: UUID(),
        title: "Road Trip Anthem",
        description: "You're driving cross-country with your best friends. The sun is setting, windows are down, and you need the perfect song to capture this moment of freedom.",
        createdAt: Date(),
        expiresAt: Date().addingTimeInterval(3600 * 8),
        isActive: true
    )
    
    return ScenarioVotingView(scenario: sampleScenario)
}
