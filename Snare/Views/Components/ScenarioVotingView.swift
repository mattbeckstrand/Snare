import SwiftUI

struct ScenarioSubmissionsView: View {
    let scenario: Scenario
    @ObservedObject private var scenarioService = ScenarioService.shared
    @Environment(\.dismiss) private var dismiss
    
    @State private var submissions: [SubmissionWithSong] = []
    @State private var userSubmissionId: UUID? = nil
    // Voting removed; keep placeholder state if needed in future
    @State private var isLoading = true
    @State private var isSelectingWinner = false
    @State private var errorMessage: String?
    @State private var selectedSongForDetail: Song? = nil
    
    private var isOwner: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id.uuidString,
              let ownerId = scenario.ownerId else { return false }
        return currentUserId.lowercased() == ownerId.lowercased()
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Header
                VStack(alignment: .leading, spacing: 12) {
                    Text(scenario.description)
                        .font(.title3)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)

                    Text(isOwner ? "Choose the winning song for your scenario" : "All submitted songs for this scenario")
                        .font(.body)
                        .foregroundColor(.secondary)
                    
                    // Submission count
                    HStack {
                        Text("\(submissions.count) song\(submissions.count == 1 ? "" : "s") submitted")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Spacer()
                        
                        // Owner guidance removed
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
                            SubmissionRow(
                                submission: submission,
                                isOwner: isOwner,
                                canSelectWinner: isOwner && Date() >= scenario.expiresAt && scenario.winnerSubmissionId == nil,
                                onSelectWinner: {
                                    guard let submissionId = submission.primarySubmission?.id else { return }
                                    selectWinner(submissionId: submissionId)
                                },
                                onTapSong: { selectedSongForDetail = submission.song }
                            )
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                        }
                    }
                    .listStyle(PlainListStyle())
                }
                
                // Error message
                if let errorMessage = errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundColor(.red)
                        .padding(.horizontal, 20)
                        .multilineTextAlignment(.center)
                }
                
                // Selection feedback for owners
                if isSelectingWinner {
                    HStack {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .blue))
                            .scaleEffect(0.8)
                        Text("Selecting winner...")
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
            }
            .navigationTitle("Submissions")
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
        .sheet(item: Binding<Song?>(
            get: { selectedSongForDetail },
            set: { selectedSongForDetail = $0 }
        )) { song in
            NewSongDetailView(song: song)
        }
    }
    
    private func selectWinner(submissionId: UUID) {
        print("[ScenarioSubmissionsView] Selecting winner: \(submissionId)")
        isSelectingWinner = true
        errorMessage = nil
        
        Task {
            do {
                try await scenarioService.selectWinner(scenarioId: scenario.id, submissionId: submissionId)
                await MainActor.run {
                    print("[ScenarioSubmissionsView] Winner selected successfully")
                    dismiss()
                }
            } catch {
                print("[ScenarioSubmissionsView] ERROR selecting winner: \(error)")
                await MainActor.run {
                    isSelectingWinner = false
                    errorMessage = "Failed to select winner: \(error.localizedDescription)"
                }
            }
        }
    }
    
    private func loadSubmissions() {
        print("[ScenarioVotingView] Loading submissions for scenario: \(scenario.id)")
        isLoading = true
        errorMessage = nil
        
        Task {
            do {
                print("[ScenarioVotingView] Calling fetchScenarioDetails...")
                let details = try await scenarioService.fetchScenarioDetails(scenarioId: scenario.id)
                let loadedSubmissions = details.submissions
                print("[ScenarioVotingView] Received \(loadedSubmissions.count) submissions")
                
                await MainActor.run {
                    submissions = loadedSubmissions
                    isLoading = false
                    // Determine user's own submission id so we can disable it
                    if let userId = AuthService.shared.session?.user.id.uuidString {
                        let target = userId.lowercased()
                        userSubmissionId = loadedSubmissions.first { submission in
                            submission.submitters.contains(where: { $0.userId.lowercased() == target })
                        }?.primarySubmission?.id
                        print("[ScenarioVotingView] Resolved userSubmissionId=\(String(describing: userSubmissionId)) for userId=\(userId))")
                    }
                    print("[ScenarioVotingView] Updated UI with \(submissions.count) submissions")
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
    
}

struct SubmissionRow: View {
    let submission: SubmissionWithSong
    let isOwner: Bool
    let canSelectWinner: Bool
    let onSelectWinner: () -> Void
    var onTapSong: (() -> Void)? = nil
    @State private var selectedProfileId: String?
    
    var body: some View {
        HStack(spacing: 12) {
            // Album artwork
            ArtworkView(item: .song(submission.song))
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            
            // Song info
            VStack(alignment: .leading, spacing: 4) {
                Text(submission.song.title)
                    .font(.body)
                    .fontWeight(.medium)
                    .foregroundColor(.primary)
                    .lineLimit(2)
                
                Text(submission.song.artist)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                // Show submitter avatars
                if submission.submitterCount > 0 {
                    let submitters = Array(submission.submitters.prefix(5))
                    HStack(spacing: 6) {
                        ForEach(Array(submitters.enumerated()), id: \.offset) { _, sub in
                            if let user = sub.user {
                                Button(action: { selectedProfileId = user.id }) {
                                    ProfileAvatar(avatarUrl: user.avatar_url, size: 18)
                                }
                                .buttonStyle(PlainButtonStyle())
                            } else {
                                Circle()
                                    .fill(Color.gray.opacity(0.2))
                                    .frame(width: 18, height: 18)
                            }
                        }
                        if submission.submitterCount > 5 {
                            Text("+\(submission.submitterCount - 5)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            
            Spacer()
            
            // Winner selection button for owners
            if canSelectWinner {
                Button(action: onSelectWinner) {
                    Text("Choose Winner")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color.blue)
                        )
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemGray6))
        )
        .sheet(isPresented: Binding<Bool>(
            get: { selectedProfileId != nil },
            set: { _ in selectedProfileId = nil }
        )) {
            if let profileId = selectedProfileId, let uuid = UUID(uuidString: profileId) {
                UserProfileView(userID: uuid)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onTapSong?() }
    }
}

#Preview {
    let sampleScenario = Scenario(
        id: UUID(),
        title: "Road Trip Anthem",
        description: "You're driving cross-country with your best friends. The sun is setting, windows are down, and you need the perfect song to capture this moment of freedom.",
        createdAt: Date(),
        expiresAt: Date().addingTimeInterval(3600 * 8),
        isActive: true,
        type: .user,
        ownerId: nil,
        visibility: .public,
        winnerSubmissionId: nil
    )
    
    ScenarioSubmissionsView(scenario: sampleScenario)
}
