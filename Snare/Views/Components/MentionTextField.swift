import SwiftUI

// MARK: - Mention TextField with Autocomplete + Song Tagging
struct MentionTextField: View {
    @Binding var text: String
    let placeholder: String
    let axis: Axis
    let onSubmit: (() -> Void)?
    // Optional external focus binding so parents can programmatically focus the field
    var externalFocus: FocusState<Bool>.Binding? = nil
    
    @State private var showingSuggestions = false
    @State private var suggestions: [Profile] = []
    @State private var currentMentionQuery = ""
    @State private var isSearching = false
    @FocusState private var isTextFieldFocused: Bool
    @State private var isEditing: Bool = false
    
    @StateObject private var mentionService = MentionService.shared
    private let musicSearch = MusicServiceManager.shared

    // Song tagging state
    @State private var showingSongSuggestions = false
    @State private var songSuggestions: [Song] = []
    @State private var albumSuggestions: [Album] = []
    @State private var currentSongQuery = ""
    @State private var isSearchingSongs = false
    @State private var showSongPicker = false
    @State private var pickedSongForTag: Song? = nil
    
    init(
        text: Binding<String>,
        placeholder: String = "Add a comment...",
        axis: Axis = .vertical,
        onSubmit: (() -> Void)? = nil,
        externalFocus: FocusState<Bool>.Binding? = nil
    ) {
        self._text = text
        self.placeholder = placeholder
        self.axis = axis
        self.onSubmit = onSubmit
        self.externalFocus = externalFocus
    }

    // Mixed suggestion item for unified list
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
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Text field with song-tag button
            HStack(spacing: 8) {
                ZStack(alignment: .topLeading) {
                    // Visible formatted overlay (mentions + song tags as blue text)
                    Group {
                        if text.isEmpty {
                            Text(placeholder)
                                .foregroundColor(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else if !isEditing {
                            SimpleMentionText(
                                text: text,
                                mentionedUsers: [],
                                onMentionTapped: nil,
                                onSongTapped: nil
                            )
                            .allowsHitTesting(false)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    // Editor layer for actual input (keep fully visible so caret shows)
                    TextField(placeholder, text: $text, axis: axis)
                        .focused($isTextFieldFocused)
                        .tint(.blue)
                        // Show native text while editing; hide when not focused so
                        // the styled overlay is the only visible rendering.
                        .foregroundColor(isEditing ? .primary : .clear)
                        .onChange(of: text) { newValue in
                            handleTextChange(newValue)
                        }
                        .onSubmit {
                            hideSuggestions()
                            onSubmit?()
                        }
                        .frame(minHeight: 20)
                        .background(Color.clear)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    isTextFieldFocused = true
                    externalFocus?.wrappedValue = true
                }
                Button(action: { showSongPicker = true }) {
                    Image(systemName: "music.note")
                        .foregroundColor(.blue)
                }
                .buttonStyle(PlainButtonStyle())
                .sheet(isPresented: $showSongPicker) {
                    SongSearchSheet(
                        selectedSong: Binding(get: { pickedSongForTag }, set: { pickedSongForTag = $0 }),
                        allowRecent: false,
                        onAlbumSelected: { album in
                            insertAlbumTag(album)
                        }
                    )
                }
                .onChange(of: pickedSongForTag) { newValue in
                    if let song = newValue {
                        insertSongTag(song)
                        // reset selection
                        DispatchQueue.main.async { pickedSongForTag = nil }
                    }
                }
            }
            
            // Suggestions dropdown
            if showingSuggestions {
                suggestionsList
                    .transition(.opacity.combined(with: .move(edge: .top)))
            } else if showingSongSuggestions {
                songAlbumSuggestionsList
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .onAppear {
            if externalFocus?.wrappedValue == true { isTextFieldFocused = true; isEditing = true }
        }
        .onChange(of: isTextFieldFocused) { newValue in
            externalFocus?.wrappedValue = newValue
            isEditing = newValue
        }
        .onChange(of: externalFocus?.wrappedValue ?? false) { newValue in
            if let ext = externalFocus, newValue != isTextFieldFocused { isTextFieldFocused = ext.wrappedValue; isEditing = ext.wrappedValue }
        }
    }
    
    private var suggestionsList: some View {
        VStack(spacing: 0) {
            if isSearching {
                HStack {
                    ProgressView()
                        .scaleEffect(0.8)
                    Text("Searching users...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            } else if suggestions.isEmpty && !currentMentionQuery.isEmpty {
                HStack {
                    Image(systemName: "person.slash")
                        .foregroundColor(.secondary)
                    Text("No users found")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(suggestions) { profile in
                        MentionSuggestionRow(profile: profile) {
                            insertMention(profile)
                        }
                        
                        if profile.id != suggestions.last?.id {
                            Divider()
                                .padding(.leading, 52)
                        }
                    }
                }
            }
        }
        .background(Color(.systemBackground))
        .cornerRadius(8)
        .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color(.systemGray4), lineWidth: 1)
        )
        .frame(maxHeight: 200)
        .padding(.top, 4)
    }
    
    private func handleTextChange(_ newText: String) {
        // Find cursor position (simplified - using end of text)
        let cursorPosition = newText.endIndex
        
        if let mentionInfo = mentionService.findCurrentMention(in: newText, cursorPosition: cursorPosition) {
            let query = mentionInfo.username
            if query != currentMentionQuery {
                currentMentionQuery = query
                searchUsers(query: query)
            }
            // Mentions take precedence over song suggestions
            hideSongSuggestions()
        } else if let songInfo = findCurrentSongQuery(in: newText, cursorPosition: cursorPosition) {
            let query = songInfo.query
            if query != currentSongQuery {
                currentSongQuery = query
                searchSongs(query: query)
            }
            // Hide user suggestions while song suggestions are active
            hideUserSuggestions()
        } else {
            hideSuggestions() // hides both
        }
    }
    
    private func searchUsers(query: String) {
        guard query.count >= 1 else {
            hideSuggestions()
            return
        }
        
        isSearching = true
        showingSuggestions = true
        
        Task {
            // Add small delay to debounce rapid typing
            try? await Task.sleep(nanoseconds: 200_000_000) // 0.2 seconds
            
            // Check if query is still current after delay
            guard query == currentMentionQuery else { return }
            
            do {
                let results = try await mentionService.searchUsers(query: query, limit: 8)
                await MainActor.run {
                    // Only update if this is still the current query
                    if query == self.currentMentionQuery {
                        self.suggestions = results
                        self.isSearching = false
                        self.showingSuggestions = !results.isEmpty || !query.isEmpty
                    }
                }
            } catch {
                await MainActor.run {
                    if query == self.currentMentionQuery {
                        self.suggestions = []
                        self.isSearching = false
                        self.showingSuggestions = false
                    }
                }
            }
        }
    }
    
    private func insertMention(_ profile: Profile) {
        guard let username = profile.username else { return }
        
        // Find the current mention being typed
        let cursorPosition = text.endIndex
        if let mentionInfo = mentionService.findCurrentMention(in: text, cursorPosition: cursorPosition) {
            // Replace the partial mention with the complete username
            let replacement = "@\(username) "
            text.replaceSubrange(mentionInfo.range, with: replacement)
        }
        
        hideUserSuggestions()
        
        // Keep focus on text field
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            isTextFieldFocused = true
        }
    }
    
    private func hideSuggestions() {
        withAnimation(.easeInOut(duration: 0.2)) {
            showingSuggestions = false
            suggestions = []
            currentMentionQuery = ""
            isSearching = false
            showingSongSuggestions = false
            songSuggestions = []
            currentSongQuery = ""
            isSearchingSongs = false
        }
    }

    private func hideUserSuggestions() {
        withAnimation(.easeInOut(duration: 0.2)) {
            showingSuggestions = false
            suggestions = []
            currentMentionQuery = ""
            isSearching = false
        }
    }

    private func hideSongSuggestions() {
        withAnimation(.easeInOut(duration: 0.2)) {
            showingSongSuggestions = false
            songSuggestions = []
            currentSongQuery = ""
            isSearchingSongs = false
        }
    }

    // MARK: - Song search via "$" trigger
    private func findCurrentSongQuery(in text: String, cursorPosition: String.Index) -> (range: Range<String.Index>, query: String)? {
        let beforeCursor = text[..<cursorPosition]
        guard let dollarIndex = beforeCursor.lastIndex(of: "$") else { return nil }
        // End the token at first space/newline after dollar
        let afterDollar = text[dollarIndex..<cursorPosition]
        if afterDollar.contains(" ") || afterDollar.contains("\n") { return nil }
        let startIndex = text.index(after: dollarIndex)
        let query = String(text[startIndex..<cursorPosition])
        // Allow empty query to immediately show suggestions
        return (range: dollarIndex..<cursorPosition, query: query)
    }

    private var songAlbumSuggestionsList: some View {
        VStack(spacing: 0) {
            if isSearchingSongs {
                HStack {
                    ProgressView().scaleEffect(0.8)
                    Text("Searching songs...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            } else if songSuggestions.isEmpty && albumSuggestions.isEmpty && !currentSongQuery.isEmpty {
                HStack {
                    Image(systemName: "music.note")
                        .foregroundColor(.secondary)
                    Text("No results found")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            } else {
                // Mixed list: interleave songs and albums for a single combined list
                let mixed: [SuggestionItem] = {
                    var items: [SuggestionItem] = []
                    var i = 0, j = 0
                    while i < songSuggestions.count || j < albumSuggestions.count {
                        if i <= j, i < songSuggestions.count { items.append(.song(songSuggestions[i])); i += 1; continue }
                        if j < albumSuggestions.count { items.append(.album(albumSuggestions[j])); j += 1; continue }
                        if i < songSuggestions.count { items.append(.song(songSuggestions[i])); i += 1 }
                    }
                    return items
                }()
                LazyVStack(spacing: 0) {
                    ForEach(mixed) { item in
                        switch item {
                        case .song(let song):
                            InlineSongSuggestionRow(song: song, tagText: "SONG") {
                                insertSongTag(song)
                            }
                        case .album(let album):
                            InlineAlbumSuggestionRow(album: album, tagText: "ALBUM") {
                                insertAlbumTag(album)
                            }
                        }
                        Divider().padding(.leading, 52)
                    }
                }
            }
        }
        .background(Color(.systemBackground))
        .cornerRadius(8)
        .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color(.systemGray4), lineWidth: 1)
        )
        .frame(maxHeight: 240)
        .padding(.top, 4)
    }

    private func searchSongs(query: String) {
        // Allow empty to still show some recents via picker button only; here, require 1+ char
        isSearchingSongs = true
        showingSongSuggestions = true
        Task {
            // small debounce
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard query == currentSongQuery else { return }
            do {
                async let songsTask = UnifiedSongService.shared.searchSongs(query: query)
                async let albumsTask = musicSearch.searchAlbums(query: query)
                let results = try await songsTask
                let albumResults = try await albumsTask
                // Sort by closeness (prefix priority then contains)
                let lower = query.lowercased()
                let sortedSongs = results.sorted { a, b in
                    let at = a.title.lowercased(); let aa = a.artist.lowercased()
                    let bt = b.title.lowercased(); let ba = b.artist.lowercased()
                    let aScore = (at.hasPrefix(lower) ? 0 : 1) + (aa.hasPrefix(lower) ? 0 : 1)
                    let bScore = (bt.hasPrefix(lower) ? 0 : 1) + (ba.hasPrefix(lower) ? 0 : 1)
                    if aScore != bScore { return aScore < bScore }
                    return (at+aa).contains(lower) && !(bt+ba).contains(lower) ? true : false
                }
                let sortedAlbums = albumResults.sorted { a, b in
                    let at = a.title.lowercased(); let aa = a.artist.lowercased()
                    let bt = b.title.lowercased(); let ba = b.artist.lowercased()
                    let aScore = (at.hasPrefix(lower) ? 0 : 1) + (aa.hasPrefix(lower) ? 0 : 1)
                    let bScore = (bt.hasPrefix(lower) ? 0 : 1) + (ba.hasPrefix(lower) ? 0 : 1)
                    if aScore != bScore { return aScore < bScore }
                    return (at+aa).contains(lower) && !(bt+ba).contains(lower) ? true : false
                }
                await MainActor.run {
                    if query == self.currentSongQuery {
                        self.songSuggestions = sortedSongs
                        self.albumSuggestions = sortedAlbums
                        self.isSearchingSongs = false
                        self.showingSongSuggestions = true
                    }
                }
            } catch {
                await MainActor.run {
                    if query == self.currentSongQuery {
                        self.songSuggestions = []
                        self.albumSuggestions = []
                        self.isSearchingSongs = false
                        self.showingSongSuggestions = false
                    }
                }
            }
        }
    }

    private func insertSongTag(_ song: Song) {
        // Determine replacement range: either current $query or append at end
        let cursorPosition = text.endIndex
        let tagText = "$[\(song.title) — \(song.artist)](song:\(song.id.uuidString)) "
        if let songInfo = findCurrentSongQuery(in: text, cursorPosition: cursorPosition) {
            text.replaceSubrange(songInfo.range, with: tagText)
        } else {
            text.append(contentsOf: tagText)
        }
        hideSongSuggestions()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { isTextFieldFocused = true }
    }

    private func insertAlbumTag(_ album: Album) {
        let cursorPosition = text.endIndex
        let tagText = "$[\(album.title) — \(album.artist)](album:\(album.id.uuidString)) "
        if let songInfo = findCurrentSongQuery(in: text, cursorPosition: cursorPosition) {
            text.replaceSubrange(songInfo.range, with: tagText)
        } else {
            text.append(contentsOf: tagText)
        }
        hideSongSuggestions()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { isTextFieldFocused = true }
    }
}

// MARK: - Mention Suggestion Row
struct MentionSuggestionRow: View {
    let profile: Profile
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // Profile avatar
                ProfileAvatar(
                    avatarUrl: profile.avatar_url,
                    size: 36,
                    borderWidth: 0,
                    borderColor: .clear
                )
                
                // User info
                VStack(alignment: .leading, spacing: 2) {
                    if let displayName = profile.displayName, !displayName.isEmpty {
                        Text(displayName)
                            .font(.system(.body, weight: .medium))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                    }
                    
                    if let username = profile.username {
                        Text("@\(username)")
                            .font(.system(.caption, weight: .regular))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                
                Spacer()
                
                // Tastemaker badge
                if profile.tastemaker == true {
                    Image(systemName: "star.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.yellow)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
        .background(
            Color.clear
                .onTapGesture(perform: onTap)
        )
    }
}

// MARK: - Preview
#Preview {
    VStack(spacing: 20) {
        MentionTextField(
            text: .constant("Hey @josh"),
            placeholder: "Write a comment..."
        )
        
        MentionTextField(
            text: .constant(""),
            placeholder: "Single line",
            axis: .horizontal
        )
    }
    .padding()
}