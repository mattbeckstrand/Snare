import SwiftUI

enum ListeningHistoryEditMode {
    case limited // For carousel access (recent history only)
    case full    // For settings access (all history with pagination)
}

struct ListeningHistoryEditView: View {
    let profile: Profile
    let mode: ListeningHistoryEditMode

    @StateObject private var viewModel: UserProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    
    @State private var isDeleting = false
    @State private var selectedEntryForDeletion: ListeningHistory?
    @State private var showDeleteConfirmation = false
    @State private var isLoadingMore = false
    
    // Multi-select state
    @State private var isSelectionMode = false
    @State private var selectedEntries: Set<UUID> = []
    @State private var showMultiDeleteConfirmation = false
    
    @StateObject private var songBlockService = SongBlockService.shared
    @State private var blockedSongIds: Set<UUID> = []
    
    init(profile: Profile, mode: ListeningHistoryEditMode = .limited) {
        self.profile = profile
        self.mode = mode
        self._viewModel = StateObject(wrappedValue: UserProfileViewModel())
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                Divider()
                songList
            }
            .background(Color(.systemBackground))
            .navigationBarHidden(true)
        }
        .onAppear {
            Task {
                guard let currentUserID = authViewModel.user?.id else { return }
                await viewModel.loadData(for: UUID(uuidString: profile.id)!, currentUserID: currentUserID)
                
                // Load blocked songs
                if let userId = UUID(uuidString: currentUserID) {
                    do {
                        let blockedIds = try await songBlockService.getBlockedSongs(for: userId)
                        await MainActor.run {
                            blockedSongIds = Set(blockedIds)
                        }
                    } catch {
                        print("Error loading blocked songs: \(error)")
                    }
                }
            }
        }
        .onDisappear {
        }
        .alert("Delete Listening Entry", isPresented: $showDeleteConfirmation) {
            Button("Cancel", role: .cancel) {
                selectedEntryForDeletion = nil
            }
            Button("Delete", role: .destructive) {
                if let entry = selectedEntryForDeletion {
                    deleteSingleEntry(entry)
                }
            }
        } message: {
            if let entry = selectedEntryForDeletion, let song = entry.song {
                Text("Are you sure you want to delete \"\(song.title)\" by \(song.artist) from your listening history? This action cannot be undone.")
            }
        }
        .alert("Delete Selected Entries", isPresented: $showMultiDeleteConfirmation) {
            Button("Cancel", role: .cancel) {
                // Keep selection
            }
            Button("Delete \(selectedEntries.count) Songs", role: .destructive) {
                deleteSelectedEntries()
            }
        } message: {
            Text("Are you sure you want to delete \(selectedEntries.count) songs from your listening history? This action cannot be undone.")
        }
    }
    
    // MARK: - Sub-views
    private var header: some View {
        VStack(spacing: 12) {
            HStack {
                // Frosted Done/Cancel button
                Button(action: {
                    if isSelectionMode {
                        exitSelectionMode()
                    } else {
                        dismiss()
                    }
                }) {
                    Text(isSelectionMode ? "Cancel" : "Done")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            .ultraThinMaterial,
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
                        )
                }
                .buttonStyle(PlainButtonStyle())
                
                Spacer()
                
                Text(isSelectionMode ? "Select Songs" : (mode == .full ? "Full Listening History" : "Edit Listening History"))
                    .appTextStyle(.title)
                    .fontWeight(.semibold)
                
                Spacer()
                
                // Selection mode toggle or Select All button
                if !viewModel.listeningHistory.isEmpty {
                    if isSelectionMode {
                        // Select All / Deselect All button
                        Button(action: {
                            if selectedEntries.count == viewModel.listeningHistory.count {
                                selectedEntries.removeAll()
                            } else {
                                selectedEntries = Set(viewModel.listeningHistory.map { $0.id })
                            }
                        }) {
                            Text(selectedEntries.count == viewModel.listeningHistory.count ? "Deselect All" : "Select All")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.blue)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(
                                    .ultraThinMaterial,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
                                )
                        }
                        .buttonStyle(PlainButtonStyle())
                    } else {
                        // Edit button
                        Button(action: {
                            isSelectionMode = true
                        }) {
                            Text("Select")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.blue)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(
                                    .ultraThinMaterial,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
                                )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
            
            // Multi-delete button when in selection mode
            if isSelectionMode && !selectedEntries.isEmpty {
                Button(action: {
                    showMultiDeleteConfirmation = true
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "trash")
                            .font(.system(size: 16, weight: .semibold))
                        Text("Delete \(selectedEntries.count) Song\(selectedEntries.count == 1 ? "" : "s")")
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(
                        Color.red,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
                    )
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(isDeleting)
                .opacity(isDeleting ? 0.5 : 1.0)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
    
    private var songList: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                if viewModel.isLoading {
                    VStack(spacing: 16) {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text("Loading listening history...")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, 40)
                } else if let error = viewModel.error {
                    VStack(spacing: 16) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 48))
                            .foregroundColor(.red.opacity(0.6))
                        Text("Failed to load history")
                            .appTextStyle(.headline)
                            .foregroundColor(.secondary)
                        Text(error)
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                        
                        Button("Try Again") {
                            Task {
                                guard let currentUserID = authViewModel.user?.id else { return }
                                await viewModel.loadData(for: UUID(uuidString: profile.id)!, currentUserID: currentUserID)
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(40)
                } else if viewModel.listeningHistory.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 48))
                            .foregroundColor(.secondary)
                        Text("No listening history found")
                            .appTextStyle(.headline)
                            .foregroundColor(.secondary)
                        Text("Your listening history will appear here once you connect your music platforms.")
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(40)
                } else {
                    ForEach(viewModel.listeningHistory) { entry in
                        if let song = entry.song {
                            ListeningHistoryEditRow(
                                entry: entry,
                                song: song,
                                isDeleting: isDeleting,
                                isSelectionMode: isSelectionMode,
                                isSelected: selectedEntries.contains(entry.id),
                                onToggleSelection: {
                                    toggleSelection(for: entry.id)
                                },
                                onDelete: {
                                    selectedEntryForDeletion = entry
                                    showDeleteConfirmation = true
                                },
                                onBlock: {
                                    toggleSongBlock(for: song.id)
                                },
                                isBlocked: blockedSongIds.contains(song.id)
                            )
                            .padding(.horizontal, 20)
                            .onAppear {
                                // Load more when reaching near the end (full mode only)
                                if mode == .full && isLastItem(entry) && !isLoadingMore {
                                    Task {
                                        await loadMoreHistory()
                                    }
                                }
                            }
                        }
                    }
                    
                    // Loading indicator for pagination
                    if mode == .full && isLoadingMore {
                        HStack {
                            Spacer()
                            ProgressView()
                                .scaleEffect(0.8)
                            Text("Loading more...")
                                .appTextStyle(.secondary)
                                .foregroundColor(.secondary)
                            Spacer()
                        }
                        .padding()
                    }
                    
                    // Note for limited mode
                    if mode == .limited && !isSelectionMode {
                        VStack(spacing: 8) {
                            Divider()
                                .padding(.horizontal, 20)
                            
                            VStack(spacing: 4) {
                                Text("Showing recent history only")
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.secondary)
                                
                                Text("To edit your full history, go to Settings → Listening History")
                                    .appTextStyle(.caption)
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 16)
                        }
                    }
                }
            }
            .padding(.vertical, 24)
        }
    }
    
    // MARK: - Helper Methods
    
    private func toggleSelection(for entryId: UUID) {
        if selectedEntries.contains(entryId) {
            selectedEntries.remove(entryId)
        } else {
            selectedEntries.insert(entryId)
        }
    }
    
    private func exitSelectionMode() {
        isSelectionMode = false
        selectedEntries.removeAll()
    }
    
    private func isLastItem(_ entry: ListeningHistory) -> Bool {
        guard let lastEntry = viewModel.listeningHistory.last else { return false }
        return entry.id == lastEntry.id
    }
    
    private func loadMoreHistory() async {
        guard !isLoadingMore else { return }
        isLoadingMore = true
        
        guard let currentUserID = authViewModel.user?.id else { return }
        await viewModel.loadData(for: UUID(uuidString: profile.id)!, currentUserID: currentUserID)
        
        isLoadingMore = false
    }
    
    private func deleteSingleEntry(_ entry: ListeningHistory) {
        Task {
            do {
                isDeleting = true
                try await SupabaseService.shared.deleteListeningHistoryEntry(entryId: entry.id)
                
                // In full mode, refresh to show more songs; in limited mode, just remove locally
                if mode == .full {
                    // Clear cache and refresh the entire list to show more songs
                    if let userId = UUID(uuidString: profile.id) {
                        SupabaseService.shared.clearListeningHistoryCache(for: userId)
                    }
                    guard let currentUserID = authViewModel.user?.id else { return }
                    await viewModel.loadData(for: UUID(uuidString: profile.id)!, currentUserID: currentUserID)
                } else {
                    // Just remove from the array in place to maintain scroll position
                    await MainActor.run {
                        viewModel.listeningHistory.removeAll { $0.id == entry.id }
                    }
                }
                
                selectedEntryForDeletion = nil
                isDeleting = false
                
                NotificationCenter.default.post(name: .listeningHistoryDidChange, object: nil)

            } catch {
                isDeleting = false
                selectedEntryForDeletion = nil
            }
        }
    }
    
    private func deleteSelectedEntries() {
        Task {
            do {
                isDeleting = true
                
                // Delete all selected entries concurrently
                await withTaskGroup(of: Void.self) { group in
                    for entryId in selectedEntries {
                        group.addTask {
                            do {
                                try await SupabaseService.shared.deleteListeningHistoryEntry(entryId: entryId)
                            } catch {
                            }
                        }
                    }
                }
                
                // In full mode, refresh to show more songs; in limited mode, just remove locally
                if mode == .full {
                    // Clear cache and refresh the entire list to show more songs
                    if let userId = UUID(uuidString: profile.id) {
                        SupabaseService.shared.clearListeningHistoryCache(for: userId)
                    }
                    guard let currentUserID = authViewModel.user?.id else { return }
                    await viewModel.loadData(for: UUID(uuidString: profile.id)!, currentUserID: currentUserID)
                    await MainActor.run {
                        selectedEntries.removeAll()
                        isSelectionMode = false
                    }
                } else {
                    // Just remove from the array in place
                    await MainActor.run {
                        viewModel.listeningHistory.removeAll { selectedEntries.contains($0.id) }
                        selectedEntries.removeAll()
                        isSelectionMode = false
                    }
                }
                
                isDeleting = false
                NotificationCenter.default.post(name: .listeningHistoryDidChange, object: nil)
            } catch {
                isDeleting = false
            }
        }
    }
    
    // MARK: - Song Blocking
    
    private func toggleSongBlock(for songId: UUID) {
        Task {
            guard let currentUserId = authViewModel.user?.id,
                  let userId = UUID(uuidString: currentUserId) else {
                return
            }
            
            do {
                if blockedSongIds.contains(songId) {
                    // Unblock
                    try await songBlockService.unblockSong(userId: userId, songId: songId)
                    await MainActor.run {
                        blockedSongIds.remove(songId)
                    }
                } else {
                    // Block
                    try await songBlockService.blockSong(userId: userId, songId: songId)
                    await MainActor.run {
                        blockedSongIds.insert(songId)
                    }
                }
                
                // Clear cache to refresh data
                if let userId = UUID(uuidString: profile.id) {
                    SupabaseService.shared.clearListeningHistoryCache(for: userId)
                }
                
            } catch {
                // Handle error
                print("Error toggling song block: \(error)")
            }
        }
    }
}

struct ListeningHistoryEditRow: View {
    let entry: ListeningHistory
    let song: Song
    let isDeleting: Bool
    let isSelectionMode: Bool
    let isSelected: Bool
    let onToggleSelection: () -> Void
    let onDelete: () -> Void
    let onBlock: () -> Void
    let isBlocked: Bool
    
    var body: some View {
        HStack(spacing: 12) {
            // Selection checkbox
            if isSelectionMode {
                Button(action: onToggleSelection) {
                    Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                        .font(.system(size: 24))
                        .foregroundColor(.blue)
                }
                .disabled(isDeleting)
                .opacity(isDeleting ? 0.5 : 1.0)
            }
            
            // Album artwork
            ArtworkView(item: .song(song))
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            
            // Song info
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .appTextStyle(.headline)
                    .lineLimit(1)
                
                Text(song.artist)
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                Text(entry.timestamp.timeAgoDisplay())
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
                
                // Show blocked status
                if isBlocked {
                    HStack(spacing: 4) {
                        Image(systemName: "slash.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.orange)
                        Text("Blocked from history")
                            .font(.system(size: 10))
                            .foregroundColor(.orange)
                    }
                }
            }
            
            Spacer()
            
            // Action buttons
            if !isSelectionMode {
                HStack(spacing: 8) {
                    // Block/Unblock button
                    Button(action: onBlock) {
                        Image(systemName: isBlocked ? "slash.circle" : "slash.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(isBlocked ? .orange : .gray)
                    }
                    .disabled(isDeleting)
                    .opacity(isDeleting ? 0.5 : 1.0)
                    
                    // Delete button
                    Button(action: onDelete) {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 24))
                            .foregroundColor(.red)
                    }
                    .disabled(isDeleting)
                    .opacity(isDeleting ? 0.5 : 1.0)
                }
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture {
            if isSelectionMode {
                onToggleSelection()
            }
        }
        .background(isSelectionMode && isSelected ? Color.blue.opacity(0.1) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
} 
