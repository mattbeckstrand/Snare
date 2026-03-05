import SwiftUI

struct ScenarioSubmissionSheet: View {
    let scenario: Scenario
    @ObservedObject private var scenarioService = ScenarioService.shared
    @Environment(\.dismiss) private var dismiss
    
    @State private var selectedSong: Song?
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    // Inline song selection state
    private let musicServiceManager = MusicServiceManager.shared
    @State private var recentHistory: [ListeningHistory] = []
    @State private var isLoadingRecent = false
    @State private var searchText = ""
    @State private var searchResults: [Song] = []
    @State private var isSearching = false
    private let supabaseService = SupabaseService.shared
    @FocusState private var isSearchFieldFocused: Bool
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Scenario text prominently at top
                VStack(alignment: .leading, spacing: 16) {
                    Text(scenario.description)
                        .font(.system(size: 22, weight: .medium))
                        .lineSpacing(4)
                        .foregroundColor(Color(.label))
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                    
                    if let song = selectedSong {
                        SelectedSongCard(song: song) { selectedSong = nil }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 16)
                
                // Search bar below scenario text
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.gray)
                    TextField("Search songs…", text: $searchText)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .focused($isSearchFieldFocused)
                        .onChange(of: searchText) { newValue in
                            if newValue.isEmpty {
                                searchResults = []
                                isSearching = false
                            } else {
                                searchSongs(query: newValue)
                            }
                        }
                    if !searchText.isEmpty {
                        Button(action: {
                            searchText = ""
                            searchResults = []
                            isSearching = false
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.gray)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)

                // List content below
                List {
                    if isSearching {
                        HStack { Spacer(); ProgressView("Searching…"); Spacer() }
                    } else if !searchText.isEmpty {
                        ForEach(searchResults, id: \.id) { song in
                            SongSearchRow(song: song) { selectedSong = song }
                        }
                    } else {
                        if isLoadingRecent {
                            HStack { Spacer(); ProgressView("Loading recent…"); Spacer() }
                        } else if recentHistory.isEmpty {
                            Text("No recent songs").foregroundColor(.secondary)
                        } else {
                            ForEach(recentHistory) { entry in
                                if let song = entry.song {
                                    SongRow(
                                        song: song,
                                        timestamp: entry.timestamp,
                                        source: nil,
                                        isSelected: selectedSong?.id == song.id,
                                        onAlbumArtTapped: { selectedSong = song },
                                        onRowTapped: { selectedSong = song },
                                        onLongPress: nil
                                    )
                                    .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                                }
                            }
                        }
                    }
                }
                .listStyle(PlainListStyle())
                .listRowSeparator(.hidden)
                .scrollDismissesKeyboard(.never)
                .onAppear {
                    loadRecentIfNeeded()
                }
                
                // Submit button fixed at bottom
                VStack {
                    Button(action: submitSong) {
                        HStack {
                            if isSubmitting {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(0.8)
                            } else {
                                Image(systemName: "paperplane.fill")
                            }
                            Text(isSubmitting ? "Submitting..." : "Submit Song")
                                .fontWeight(.medium)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(selectedSong != nil ? AppColors.accent : Color.gray)
                        )
                        .foregroundColor(.white)
                    }
                    .disabled(selectedSong == nil || isSubmitting)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                }
                .background(Color(.systemBackground))
            }
            .navigationTitle("Submit Song")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                        print("[Scenario][SubmissionSheet] Cancel tapped")
                    }
                }
            }
        }
        // No additional sheet – selection is inline
    }
    
    private func submitSong() {
        guard let song = selectedSong else { 
            print("[ScenarioSubmissionSheet] ERROR: No song selected")
            return 
        }
        
        print("[ScenarioSubmissionSheet] Starting song submission")
        print("[ScenarioSubmissionSheet] Song: '\(song.title)' by '\(song.artist)'")
        print("[ScenarioSubmissionSheet] Scenario ID: \(scenario.id)")
        
        isSubmitting = true
        errorMessage = nil
        
        Task<Void, Never>(priority: .userInitiated) {
            do {
                try await scenarioService.submitSong(song, for: scenario.id)
                print("[ScenarioSubmissionSheet] Song submitted successfully")
                
                await MainActor.run {
                    isSubmitting = false
                    dismiss()
                    print("[Scenario][SubmissionSheet] Dismiss after submit")
                }
            } catch {
                print("[ScenarioSubmissionSheet] ERROR submitting song: \(error)")
                await MainActor.run {
                    isSubmitting = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - Inline Recent/Search Helpers
extension ScenarioSubmissionSheet {
    @ViewBuilder
    fileprivate var recentList: some View {
        Group {
            if isLoadingRecent {
                ProgressView("Loading recent…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if recentHistory.isEmpty {
                Text("No recent songs")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(recentHistory) { entry in
                            if let song = entry.song {
                                SongRow(
                                    song: song,
                                    timestamp: entry.timestamp,
                                    source: nil,
                                    isSelected: selectedSong?.id == song.id,
                                    onAlbumArtTapped: { selectedSong = song },
                                    onRowTapped: { selectedSong = song },
                                    onLongPress: nil
                                )
                                .padding(.horizontal, 12)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: 280)
            }
        }
    }
    
    @ViewBuilder
    fileprivate var searchArea: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.gray)
                TextField("Search songs…", text: $searchText)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .onChange(of: searchText) { newValue in
                        searchSongs(query: newValue)
                    }
            }
            if isSearching {
                ProgressView("Searching…")
                    .frame(maxWidth: .infinity)
            }
            List(searchResults, id: \.id) { song in
                SongSearchRow(song: song) { selectedSong = song }
            }
            .listStyle(PlainListStyle())
            .frame(maxHeight: 260)
        }
    }
    
    fileprivate func loadRecentIfNeeded() {
        guard recentHistory.isEmpty && !isLoadingRecent else { return }
        isLoadingRecent = true
        Task<Void, Never>(priority: .userInitiated) {
            do {
                // Fetch normalized listening history like other parts of the app
                guard let currentUser = AuthService.shared.session?.user.id else {
                    await MainActor.run { 
                        recentHistory = []
                        isLoadingRecent = false 
                    }
                    return
                }
                let history = try await supabaseService.fetchListeningHistory(userId: currentUser, limit: 50)
                // Deduplicate by song.id, newest first
                var seen: Set<UUID> = []
                var unique: [ListeningHistory] = []
                for entry in history.sorted(by: { $0.timestamp > $1.timestamp }) {
                    if let song = entry.song, !seen.contains(song.id) {
                        unique.append(entry)
                        seen.insert(song.id)
                        if unique.count >= 30 { break }
                    }
                }
                await MainActor.run {
                    recentHistory = unique
                    isLoadingRecent = false
                }
            } catch {
                await MainActor.run {
                    recentHistory = []
                    isLoadingRecent = false
                }
            }
        }
    }
    
    fileprivate func searchSongs(query: String) {
        guard !query.isEmpty else {
            searchResults = []
            return
        }
        isSearching = true
        Task<Void, Never>(priority: .userInitiated) {
            do {
                let songs = try await UnifiedSongService.shared.searchSongs(query: query)
                await MainActor.run {
                    self.searchResults = songs
                    self.isSearching = false
                }
            } catch {
                await MainActor.run {
                    self.searchResults = []
                    self.isSearching = false
                }
            }
        }
    }
}

struct SelectedSongCard: View {
    let song: Song
    let onRemove: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            // Album artwork (consistent with app-wide rendering)
            ArtworkView(item: .song(song))
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            
            // Song info
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.body)
                    .fontWeight(.medium)
                    .lineLimit(1)
                
                Text(song.artist)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                if !song.album.isEmpty {
                    Text(song.album)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            
            Spacer()
            
            // Remove button
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundColor(.gray)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.blue, lineWidth: 1)
                )
        )
    }
}

struct SongSearchSheet: View {
    @Binding var selectedSong: Song?
    @Environment(\.dismiss) private var dismiss

    @State private var searchText = ""
    @State private var searchResults: [Song] = []
    @State private var albumResults: [Album] = []
    @State private var isSearching = false
    private let musicServiceManager = MusicServiceManager.shared

    // Configuration: allow/hide recent plays UI
    var allowRecent: Bool = true
    // Optional callback to enable album selection in results
    var onAlbumSelected: ((Album) -> Void)? = nil
    // When true, the sheet shows albums only (no songs)
    var albumsOnly: Bool = false
    
    // Recent plays support
    enum PickerMode: String, CaseIterable { case recent = "Recent", search = "Search" }
    @State private var pickerMode: PickerMode = .recent
    @State private var recentSongs: [Song] = []
    @State private var isLoadingRecent = false
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if allowRecent {
                    // Mode picker
                    Picker("Mode", selection: $pickerMode) {
                        ForEach(PickerMode.allCases, id: \.self) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .padding(.horizontal)
                    .padding(.top, 12)
                    
                    // Content per mode
                    if pickerMode == .recent {
                        recentList
                            .onAppear(perform: loadRecentIfNeeded)
                    } else {
                        searchArea
                    }
                } else {
                    // Search-only mode
                    searchArea
                }
            }
            .navigationTitle(albumsOnly ? "Select Album" : "Select Song")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
    
    // MARK: - Recent
    @ViewBuilder
    private var recentList: some View {
        Group {
            if isLoadingRecent {
                ProgressView("Loading recent...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if recentSongs.isEmpty {
                VStack(spacing: 8) {
                    Text("No recent songs")
                        .foregroundColor(.secondary)
                    Text("Play something or use Search")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(recentSongs, id: \.id) { song in
                    SongSearchRow(song: song) {
                        selectedSong = song
                        dismiss()
                    }
                }
                .listStyle(PlainListStyle())
            }
        }
    }
    
    private func loadRecentIfNeeded() {
        guard recentSongs.isEmpty && !isLoadingRecent else { return }
        isLoadingRecent = true
        print("[SongSearchSheet] Loading recent songs…")
        Task<Void, Never>(priority: .userInitiated) {
            do {
                // Use UnifiedSongService to fetch most recent unique songs
                let songs = try await UnifiedSongService.shared.getRecentlyPlayed(limit: 30)
                await MainActor.run {
                    recentSongs = songs
                    isLoadingRecent = false
                    print("[SongSearchSheet] Loaded \(songs.count) recent songs")
                }
            } catch {
                await MainActor.run {
                    recentSongs = []
                    isLoadingRecent = false
                    print("[SongSearchSheet] ERROR loading recent songs: \(error)")
                }
            }
        }
    }
    
    // MARK: - Search
    @ViewBuilder
    private var searchArea: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.gray)
                TextField(albumsOnly ? "Search albums…" : "Search songs…", text: $searchText)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .onChange(of: searchText) { newValue in
                        searchSongs(query: newValue)
                    }
            }
            .padding()
            
            Divider()
            
            if isSearching {
                ProgressView("Searching…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if albumsOnly {
                List(albumResults) { album in
                    Button(action: {
                        onAlbumSelected?(album)
                        dismiss()
                    }) {
                        HStack(spacing: 12) {
                            AsyncImage(url: URL(string: album.artworkUrl)) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } placeholder: {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color(.systemGray5))
                                    .overlay(
                                        Image(systemName: "opticaldisc")
                                            .foregroundColor(.gray)
                                            .font(.caption)
                                    )
                            }
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(album.title)
                                    .font(.body)
                                    .fontWeight(.medium)
                                    .lineLimit(1)
                                    .foregroundColor(.primary)
                                Text(album.artist)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text("ALBUM")
                                .font(.caption2.bold())
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.purple))
                        }
                    }
                    .buttonStyle(PlainButtonStyle())
                    .padding(.vertical, 4)
                }
                .listStyle(PlainListStyle())
            } else if searchResults.isEmpty && (onAlbumSelected == nil || albumResults.isEmpty) && !searchText.isEmpty {
                Text("No results found")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Interleave songs and albums: song, album, song, song, album…
                let mixed: [SuggestionItem] = {
                    var items: [SuggestionItem] = []
                    var i = 0, j = 0
                    while i < searchResults.count || j < albumResults.count {
                        if i <= j, i < searchResults.count { items.append(.song(searchResults[i])); i += 1; continue }
                        if j < albumResults.count { items.append(.album(albumResults[j])); j += 1; continue }
                        if i < searchResults.count { items.append(.song(searchResults[i])); i += 1 }
                    }
                    return items
                }()
                List(mixed) { item in
                    switch item {
                    case .song(let song):
                        SongSearchRow(song: song, onSelect: {
                            selectedSong = song
                            dismiss()
                        }, tagText: "SONG")
                    case .album(let album):
                        Button(action: {
                            onAlbumSelected?(album)
                            dismiss()
                        }) {
                            HStack(spacing: 12) {
                                AsyncImage(url: URL(string: album.artworkUrl)) { image in
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(Color(.systemGray5))
                                        .overlay(
                                            Image(systemName: "opticaldisc")
                                                .foregroundColor(.gray)
                                                .font(.caption)
                                        )
                                }
                                .frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(album.title)
                                        .font(.body)
                                        .fontWeight(.medium)
                                        .lineLimit(1)
                                        .foregroundColor(.primary)
                                    Text(album.artist)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text("ALBUM")
                                    .font(.caption2.bold())
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.purple))
                            }
                        }
                        .buttonStyle(PlainButtonStyle())
                        .padding(.vertical, 4)
                    }
                }
                .listStyle(PlainListStyle())
            }
        }
    }

    // MARK: - Mixed result identifer
    private enum SuggestionItem: Identifiable {
        case song(Song)
        case album(Album)
        var id: String {
            switch self {
            case .song(let s): return "song-\(s.id)"
            case .album(let a): return "album-\(a.id)"
            }
        }
    }
    
    private func searchSongs(query: String) {
        guard !query.isEmpty else {
            searchResults = []
            albumResults = []
            return
        }
        
        isSearching = true
        print("[SongSearchSheet] Searching songs for query: \(query)")
        
        Task<Void, Never>(priority: .userInitiated) {
            do {
                let songs: [Song]
                let albums: [Album]
                if albumsOnly {
                    songs = []
                    albums = try await musicServiceManager.searchAlbums(query: query)
                } else {
                    async let songsTask = UnifiedSongService.shared.searchSongs(query: query)
                    async let albumsTask: [Album] = onAlbumSelected == nil ? [] : (try await musicServiceManager.searchAlbums(query: query))
                    songs = try await songsTask
                    albums = try await albumsTask
                }
                // Sort by closeness to text (prefix → case-insensitive contains)
                let lower = query.lowercased()
                let sortedSongs = songs.sorted { a, b in
                    let at = a.title.lowercased()
                    let aa = a.artist.lowercased()
                    let bt = b.title.lowercased()
                    let ba = b.artist.lowercased()
                    let aScore = (at.hasPrefix(lower) ? 0 : 1) + (aa.hasPrefix(lower) ? 0 : 1)
                    let bScore = (bt.hasPrefix(lower) ? 0 : 1) + (ba.hasPrefix(lower) ? 0 : 1)
                    if aScore != bScore { return aScore < bScore }
                    return (at+aa).contains(lower) && !(bt+ba).contains(lower) ? true : false
                }
                let sortedAlbums = albums.sorted { a, b in
                    let at = a.title.lowercased()
                    let aa = a.artist.lowercased()
                    let bt = b.title.lowercased()
                    let ba = b.artist.lowercased()
                    let aScore = (at.hasPrefix(lower) ? 0 : 1) + (aa.hasPrefix(lower) ? 0 : 1)
                    let bScore = (bt.hasPrefix(lower) ? 0 : 1) + (ba.hasPrefix(lower) ? 0 : 1)
                    if aScore != bScore { return aScore < bScore }
                    return (at+aa).contains(lower) && !(bt+ba).contains(lower) ? true : false
                }
                await MainActor.run {
                    self.searchResults = songs
                    self.albumResults = sortedAlbums
                    self.isSearching = false
                    print("[SongSearchSheet] Found \(songs.count) songs and \(albums.count) albums for query: \(query)")
                }
            } catch {
                await MainActor.run {
                    self.searchResults = []
                    self.albumResults = []
                    self.isSearching = false
                    print("[SongSearchSheet] ERROR searching songs: \(error)")
                }
            }
        }
    }
}

struct SongSearchRow: View {
    let song: Song
    let onSelect: () -> Void
    var tagText: String? = nil
    
    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                AsyncImage(url: song.artworkURL) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color(.systemGray5))
                        .overlay(
                            Image(systemName: "music.note")
                                .foregroundColor(.gray)
                                .font(.caption)
                        )
                }
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.body)
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .foregroundColor(.primary)
                    
                    Text(song.artist)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                Spacer()
                if let tagText = tagText {
                    Text(tagText)
                        .font(.caption2.bold())
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.blue))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
        .padding(.vertical, 4)
    }
}

// Inline suggestion rows used by MentionTextField
struct InlineSongSuggestionRow: View {
    let song: Song
    let tagText: String
    let onTap: () -> Void
    var body: some View {
        SongSearchRow(song: song, onSelect: onTap, tagText: tagText)
            .padding(.horizontal, 0)
    }
}

struct InlineAlbumSuggestionRow: View {
    let album: Album
    let tagText: String
    let onTap: () -> Void
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                AsyncImage(url: URL(string: album.artworkUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color(.systemGray5))
                        .overlay(
                            Image(systemName: "opticaldisc")
                                .foregroundColor(.gray)
                                .font(.caption)
                        )
                }
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 2) {
                    Text(album.title)
                        .font(.body)
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .foregroundColor(.primary)
                    Text(album.artist)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Text(tagText)
                    .font(.caption2.bold())
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.purple))
            }
        }
        .buttonStyle(PlainButtonStyle())
        .padding(.vertical, 4)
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
    
    ScenarioSubmissionSheet(scenario: sampleScenario)
}
