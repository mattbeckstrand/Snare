import SwiftUI

// MARK: - Review Edit Sheet
struct ReviewEditSheet: View {
    let review: UserFavorite
    var onDismiss: () -> Void
    var onSave: (String, Double?) -> Void
    @State private var editedReviewText: String
    @State private var editedRating: Double
    @State private var isSaving = false
    @StateObject private var reviewService = UnifiedReviewService.shared
    @Environment(\.presentationMode) private var presentationMode
    // Attachments (albums only)
    @State private var tracklist: [Song] = []
    @State private var isLoadingTracklist: Bool = false
    @State private var selectedSongIds: [UUID] = []
    @State private var originalSelectedSongIds: [UUID] = []
    @State private var attachmentsChanged: Bool = false
    @State private var showTrackSelector: Bool = false
    
    init(review: UserFavorite, onDismiss: @escaping () -> Void, onSave: @escaping (String, Double?) -> Void) {
        self.review = review
        self.onDismiss = onDismiss
        self.onSave = onSave
        _editedReviewText = State(initialValue: review.review ?? "")
        _editedRating = State(initialValue: review.rating ?? 0)
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Star rating with half steps
                    StarRatingSliderView(
                        rating: $editedRating,
                        size: 32,
                        onRatingChanged: { _ in }
                    )
                    .padding(.top, 32)
                    .frame(maxWidth: .infinity, alignment: .center)
                    
                    // Text editor
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $editedReviewText)
                            .appTextStyle(.body)
                            .appForeground(AppColors.primary)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(Color.white)
                                    .shadow(color: .black.opacity(0.04), radius: 4, x: 0, y: 2)
                            )
                            .frame(minHeight: 120)
                            .onChange(of: editedReviewText) { _ in
                                // Ensure no artificial truncation is applied here; filtering happens on save
                            }
                        if editedReviewText.isEmpty {
                            Text("Write your review…")
                                .appTextStyle(.body)
                                .appForeground(AppColors.secondary)
                                .padding(.leading, 20)
                                .padding(.top, 20)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    // Attachments UI when editing album review
                    if review.itemType == "album", let album = review.toAlbum() {
                        attachmentsSection(album: album)
                    }
                    Spacer(minLength: 0)
                }
                .padding()
                .background(Color.white.ignoresSafeArea())
            }
            .scrollDismissesKeyboard(.interactively)
            .sheet(isPresented: $showTrackSelector) { NavigationStack { trackSelectorView } }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Button("Cancel") {
                        onDismiss()
                        presentationMode.wrappedValue.dismiss()
                    }
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.gray.opacity(0.1))
                    )
                    Spacer()
                    Button(action: saveReview) {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("Save")
                                .appTextStyle(.body)
                                .foregroundColor(.white)
                                .padding(.horizontal, 32)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(Color.blue)
                                )
                        }
                    }
                    .disabled(isSaving)
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
                .background(Color.white.ignoresSafeArea())
            }
            .navigationBarHidden(true)
        }
    }
    
    private func saveReview() {
        isSaving = true
        Task {
            do {
                let trimmedText = editedReviewText.trimmingCharacters(in: .whitespacesAndNewlines)
                switch review.itemType {
                case "song":
                    if let song = review.toSong() {
                        try await reviewService.updateReview(for: song, review: trimmedText, rating: editedRating > 0 ? editedRating : nil)
                    }
                case "album":
                    if let album = review.toAlbum() {
                        if !selectedSongIds.isEmpty {
                            let orderedSongs: [Song] = selectedSongIds.compactMap { id in tracklist.first(where: { $0.id == id }) }
                            if !orderedSongs.isEmpty {
                                try await reviewService.updateReview(for: album, review: trimmedText, rating: editedRating > 0 ? editedRating : nil, attachedSongs: orderedSongs)
                            } else {
                                try await reviewService.updateReview(for: album, review: trimmedText, rating: editedRating > 0 ? editedRating : nil, attachedSongIds: selectedSongIds)
                            }
                        } else {
                            // If user cleared attachments explicitly, send empty list; otherwise preserve
                            if attachmentsChanged && !originalSelectedSongIds.isEmpty {
                                try await reviewService.updateReview(for: album, review: trimmedText, rating: editedRating > 0 ? editedRating : nil, attachedSongIds: [])
                            } else {
                                try await reviewService.updateReview(for: album, review: trimmedText, rating: editedRating > 0 ? editedRating : nil)
                            }
                        }
                    }
                case "artist":
                    if let artist = review.title {
                        try await reviewService.updateReview(for: artist, review: trimmedText, rating: editedRating > 0 ? editedRating : nil)
                    }
                default:
                    break
                }
                await MainActor.run {
                    isSaving = false
                    onSave(trimmedText, editedRating > 0 ? editedRating : nil)
                    presentationMode.wrappedValue.dismiss()
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                }
            }
        }
    }

    // MARK: - Attachments Helpers (Edit)
    @ViewBuilder
    private func attachmentsSection(album: Album) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Attached songs")
                    .appTextStyle(.body)
                Spacer()
                Button(action: { showTrackSelector = true }) {
                    HStack(spacing: 6) {
                        Image(systemName: "plus.circle.fill")
                        Text("Pick from tracklist")
                    }
                }
                .disabled(isLoadingTracklist)
            }
            if selectedSongIds.isEmpty {
                Text("No songs attached")
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(selectedSongIds.enumerated()), id: \.element) { index, songId in
                        if let song = tracklist.first(where: { $0.id == songId }) {
                            HStack(spacing: 12) {
                                ArtworkView(item: .song(song))
                                    .frame(width: 44, height: 44)
                                    .cornerRadius(8)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title).font(.system(size: 15, weight: .semibold))
                                    Text(song.artist).appTextStyle(.secondary).foregroundColor(.secondary)
                                }
                                Spacer()
                                VStack(spacing: 8) {
                                    Button(action: { moveAttachment(from: index, to: max(0, index - 1)) }) { Image(systemName: "chevron.up") }.disabled(index == 0)
                                    Button(action: { moveAttachment(from: index, to: min(selectedSongIds.count - 1, index + 1)) }) { Image(systemName: "chevron.down") }.disabled(index >= selectedSongIds.count - 1)
                                }
                                Button(role: .destructive, action: { removeAttachment(at: index) }) { Image(systemName: "trash") }
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color(.systemGray6)))
                        }
                    }
                }
            }
        }
        .onAppear {
            Task {
                await loadTracklist(for: album)
                // Load existing attachments from metadata
                let existing = await reviewService.getAttachedSongIds(for: album)
                await MainActor.run {
                    self.selectedSongIds = existing
                    self.originalSelectedSongIds = existing
                    self.attachmentsChanged = false
                }
            }
        }
    }
    private func loadTracklist(for album: Album) async {
        guard !isLoadingTracklist else { return }
        await MainActor.run { isLoadingTracklist = true }
        do {
            if await AppleMusicAuthService.shared.isAuthorized() == false {
                // Do not prompt here; gracefully fall back to DB songs
                let fallback = try await MusicService.shared.getSongsByAlbum(album.title)
                let token = album.artist.lowercased().components(separatedBy: " & ").first ?? album.artist.lowercased()
                let filtered = fallback.filter { $0.artist.lowercased().contains(token) }
                await MainActor.run { self.tracklist = filtered; self.isLoadingTracklist = false }
                return
            }
            var tracks: [Song] = []
            if await AppleMusicAuthService.shared.isAuthorized() {
                if let amId = album.appleMusicId, !amId.isEmpty {
                    tracks = try await AppleMusicService.shared.getAlbumTracks(albumId: amId)
                } else {
                    tracks = try await AppleMusicService.shared.getAlbumTracks(albumName: album.title, artistName: album.artist)
                }
            }
            var spotifyTracks: [Song] = []
            if let spotifyId = album.spotifyId, !spotifyId.isEmpty {
                spotifyTracks = (try? await SpotifyService.shared.getAlbumTracks(albumId: spotifyId)) ?? []
            } else {
                if let first = try? await SpotifyService.shared.searchAlbums(query: "\(album.title) \(album.artist)", limit: 1).first, let sId = first.spotifyId {
                    spotifyTracks = (try? await SpotifyService.shared.getAlbumTracks(albumId: sId)) ?? []
                }
            }
            if tracks.isEmpty || (!spotifyTracks.isEmpty && tracks.count < spotifyTracks.count) {
                func key(_ s: Song) -> String {
                    let t = s.title.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "", options: .regularExpression)
                    let a = s.artist.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "", options: .regularExpression)
                    return "\(t)|\(a)"
                }
                var seen = Set(tracks.map { key($0) })
                var merged = tracks
                for s in spotifyTracks {
                    let k = key(s)
                    if !seen.contains(k) { merged.append(s); seen.insert(k) }
                }
                tracks = merged
            }
            await MainActor.run { self.tracklist = tracks; self.isLoadingTracklist = false }
        } catch {
            // Fallback to DB search if MusicKit fetch fails
            do {
                let fallback = try await MusicService.shared.getSongsByAlbum(album.title)
                let token = album.artist.lowercased().components(separatedBy: " & ").first ?? album.artist.lowercased()
                let filtered = fallback.filter { $0.artist.lowercased().contains(token) }
                await MainActor.run { self.tracklist = filtered; self.isLoadingTracklist = false }
            } catch {
                await MainActor.run { self.isLoadingTracklist = false }
            }
        }
    }
    private var trackSelectorView: some View {
        VStack {
            List {
                ForEach(tracklist, id: \.id) { song in
                    HStack(spacing: 12) {
                        ArtworkView(item: .song(song)).frame(width: 44, height: 44).cornerRadius(8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title).font(.system(size: 15, weight: .semibold))
                            Text(song.artist).appTextStyle(.secondary).foregroundColor(.secondary)
                        }
                        Spacer()
                        let isSelected = selectedSongIds.contains(song.id)
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle").foregroundColor(isSelected ? .blue : Color(.tertiaryLabel))
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { toggleAttachment(song) }
                }
            }
            .navigationTitle("Pick Songs")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button("Close") { showTrackSelector = false } }
                ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { showTrackSelector = false } }
            }
        }
    }
    private func toggleAttachment(_ song: Song) {
        if let idx = selectedSongIds.firstIndex(of: song.id) { selectedSongIds.remove(at: idx) } else { selectedSongIds.append(song.id) }
        attachmentsChanged = true
    }
    private func moveAttachment(from: Int, to: Int) {
        guard from != to, from >= 0, to >= 0, from < selectedSongIds.count, to < selectedSongIds.count else { return }
        var ids = selectedSongIds
        let item = ids.remove(at: from)
        ids.insert(item, at: to)
        selectedSongIds = ids
        attachmentsChanged = true
    }
    private func removeAttachment(at index: Int) { guard index >= 0 && index < selectedSongIds.count else { return }; selectedSongIds.remove(at: index); attachmentsChanged = true }
} 