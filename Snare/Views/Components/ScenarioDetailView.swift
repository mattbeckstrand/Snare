import SwiftUI

struct ScenarioDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let scenarioWithStats: ScenarioWithStats
    @State private var showingSubmissionSheet = false
    @State private var submissions: [SubmissionWithSong] = []
    @State private var isLoadingSubmissions = true
    @State private var showDeleteConfirm = false
    @State private var isDeleting = false
    @State private var selectedProfileId: String?
    @State private var showReportOwnerSheet = false
    @State private var winnerSubmissionIdOverride: UUID? = nil
    @State private var isSelectingWinner = false
    @State private var selectedSubmissionId: UUID? = nil
    @State private var selectedSongForDetail: Song? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Scenario prompt header
                HStack(alignment: .top) {
                    Text(scenarioWithStats.scenario.description)
                        .font(.title2)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if Date() < scenarioWithStats.scenario.expiresAt {
                        Menu {
                            if isOwner {
                                if effectiveWinnerId == nil {
                                    Button { isSelectingWinner = true } label: {
                                        Label("Choose winner", systemImage: "crown")
                                    }
                                }
                                Button(role: .destructive) { showDeleteConfirm = true } label: {
                                    Label("Delete Scenario", systemImage: "trash")
                                }
                            } else {
                                Button(role: .destructive) { showReportOwnerSheet = true } label: {
                                    Label("Report", systemImage: "exclamationmark.bubble")
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 16, weight: .semibold))
                                .frame(width: 34, height: 34)
                                .background(
                                    .ultraThinMaterial,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
                                )
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 16)
                .background(Color(.systemBackground))
                
                // Playlist section
                ScrollView {
                    LazyVStack(spacing: 0) {
                if isSelectingWinner {
                            HStack(spacing: 12) {
                                Image(systemName: "crown")
                                    .foregroundColor(.yellow)
                                Text("Tap a song to select the winner")
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Button("Cancel") {
                                    isSelectingWinner = false
                                    selectedSubmissionId = nil
                                }
                                .buttonStyle(.borderless)
                                Button("Submit") {
                                    if let subId = selectedSubmissionId { crownWinner(submissionId: subId) }
                                    isSelectingWinner = false
                                }
                                .disabled(selectedSubmissionId == nil)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color(.secondarySystemBackground))
                            )
                            .padding(.horizontal, 16)
                            .padding(.bottom, 8)
                        }
                        if isLoadingSubmissions {
                            // Loading state
                            ForEach(0..<3, id: \.self) { _ in
                                ScenarioPlaylistSongRowSkeleton()
                            }
                        } else if submissions.isEmpty {
                            // Empty state
                            VStack(spacing: 16) {
                                Image(systemName: "music.note.list")
                                    .font(.system(size: 40))
                                    .foregroundColor(.secondary.opacity(0.6))
                                
                                Text("No songs yet")
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                
                                Text("Be the first to add a song to this scenario")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(.top, 60)
                            .padding(.horizontal, 40)
                        } else {
                            // Song list
                            ForEach(Array(submissions.enumerated()), id: \.element.song.id) { index, submission in
                                let primaryId = submission.primarySubmission?.id
                                ScenarioPlaylistSongRow(
                                    submission: submission,
                                    index: index + 1,
                                    onProfileTap: { profileId in
                                        selectedProfileId = profileId
                                    },
                                    selectionMode: isSelectingWinner,
                                    isSelected: selectedSubmissionId == primaryId
                                )
                                .onTapGesture {
                                    if isSelectingWinner {
                                        selectedSubmissionId = primaryId
                                    } else {
                                        selectedSongForDetail = submission.song
                                    }
                                }
                            }
                        }
                        
                        // Add some bottom padding
                        Color.clear.frame(height: 100)
                    }
                }
                .background(Color(.systemBackground))
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Done") { dismiss() }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 16) {
                    if scenarioWithStats.canSubmit {
                        Button(action: { showingSubmissionSheet = true }) {
                            Image(systemName: "plus")
                                .font(.system(size: 18, weight: .medium))
                        }
                    }
                    Menu {
                        if isOwner {
                            Button(role: .destructive) { showDeleteConfirm = true } label: { Label("Delete Scenario", systemImage: "trash") }
                        } else {
                            Button(role: .destructive) { showReportOwnerSheet = true } label: { Label("Report", systemImage: "exclamationmark.bubble") }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                }
            }
        }
        .sheet(isPresented: $showingSubmissionSheet) {
            ScenarioSubmissionSheet(scenario: scenarioWithStats.scenario)
        }
        .sheet(isPresented: Binding<Bool>(
            get: { selectedProfileId != nil },
            set: { _ in selectedProfileId = nil }
        )) {
            if let profileId = selectedProfileId, let uuid = UUID(uuidString: profileId) {
                UserProfileView(userID: uuid)
            }
        }
        .sheet(isPresented: $showReportOwnerSheet) {
            if let owner = scenarioWithStats.scenario.ownerId, let uuid = UUID(uuidString: owner) {
                ReportSheet(contentType: .user(id: uuid), onDismiss: { showReportOwnerSheet = false })
            }
        }
        .sheet(item: Binding<Song?>(
            get: { selectedSongForDetail },
            set: { selectedSongForDetail = $0 }
        )) { song in
            NewSongDetailView(song: song)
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
        .onAppear {
            loadSubmissions()
        }
    }

    // MARK: - Data Loading
    private func loadSubmissions() {
        isLoadingSubmissions = true
        Task {
            do {
                let details = try await ScenarioService.shared.fetchScenarioDetails(scenarioId: scenarioWithStats.scenario.id)
                let sortedSubmissions = details.submissions.sorted { a, b in
                    // Sort by creation time (earliest first for chronological order)
                    let timeA = a.submitters.first?.createdAt ?? Date()
                    let timeB = b.submitters.first?.createdAt ?? Date()
                    return timeA < timeB
                }
                
                await MainActor.run {
                    self.submissions = sortedSubmissions
                    self.isLoadingSubmissions = false
                }
            } catch {
                await MainActor.run {
                    self.isLoadingSubmissions = false
                }
                print("[ScenarioDetailView] Failed to load submissions: \(error)")
            }
        }
    }
    
    private func handleSongTap(_ song: Song) {
        // TODO: Implement song preview/details
        print("[ScenarioDetailView] Song tapped: \(song.title)")
    }

    // MARK: - Owner helpers
    private var isOwner: Bool {
        let currentUserId = AuthService.shared.session?.user.id.uuidString.lowercased()
        return currentUserId != nil && scenarioWithStats.scenario.ownerId?.lowercased() == currentUserId
    }

    private var effectiveWinnerId: UUID? { winnerSubmissionIdOverride ?? scenarioWithStats.scenario.winnerSubmissionId }

    private func crownWinner(submissionId: UUID) {
        Task {
            do {
                try await ScenarioService.shared.selectWinner(scenarioId: scenarioWithStats.scenario.id, submissionId: submissionId)
                await MainActor.run { self.winnerSubmissionIdOverride = submissionId }
            } catch {
                print("[ScenarioDetailView] Crown winner failed: \(error)")
            }
        }
    }

    private func deleteScenarioIfOwner() async {
        guard isOwner else { return }
        if isDeleting { return }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await ScenarioService.shared.deleteUserScenario(id: scenarioWithStats.scenario.id)
            await MainActor.run {
                dismiss()
            }
        } catch {
            print("[ScenarioDetailView] Failed to delete scenario: \(error)")
        }
    }
}

// MARK: - Scenario Playlist Row Component
struct ScenarioPlaylistSongRow: View {
    let submission: SubmissionWithSong
    let index: Int
    let onProfileTap: (String) -> Void
    var selectionMode: Bool = false
    var isSelected: Bool = false
    
    var body: some View {
        HStack(spacing: 12) {
            // Track number
            Text("\(index)")
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundColor(.secondary)
                .frame(width: 24, alignment: .trailing)
            
            // Album artwork
            ArtworkView(item: .song(submission.song))
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            
            // Song info
            VStack(alignment: .leading, spacing: 2) {
                Text(submission.song.title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(submission.song.artist)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            // Submitter info
            HStack(spacing: 8) {
                if let submitter = submission.submitters.first?.user {
                    Button(action: {
                        onProfileTap(submitter.id)
                    }) {
                        ProfileAvatar(avatarUrl: submitter.avatar_url, size: 28)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    // Fallback for missing user data
                    Circle()
                        .fill(Color.secondary.opacity(0.3))
                        .frame(width: 28, height: 28)
                }
                if selectionMode {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(isSelected ? .green : .secondary)
                        .font(.system(size: 18, weight: .semibold))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
        .contentShape(Rectangle())
    }
}

// MARK: - Loading Skeleton
struct ScenarioPlaylistSongRowSkeleton: View {
    var body: some View {
        HStack(spacing: 12) {
            // Track number placeholder
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.secondary.opacity(0.2))
                .frame(width: 24, height: 16)
            
            // Album artwork placeholder
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.secondary.opacity(0.2))
                .frame(width: 48, height: 48)
            
            // Song info placeholders
            VStack(alignment: .leading, spacing: 4) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.secondary.opacity(0.2))
                    .frame(height: 16)
                    .frame(maxWidth: 180)
                
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.secondary.opacity(0.1))
                    .frame(height: 14)
                    .frame(maxWidth: 120)
            }
            
            Spacer()
            
            // Avatar placeholder
            Circle()
                .fill(Color.secondary.opacity(0.2))
                .frame(width: 28, height: 28)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
    }
}

