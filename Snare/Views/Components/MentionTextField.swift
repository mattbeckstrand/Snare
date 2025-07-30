import SwiftUI

// MARK: - Mention TextField with Autocomplete
struct MentionTextField: View {
    @Binding var text: String
    let placeholder: String
    let axis: Axis
    let onSubmit: (() -> Void)?
    
    @State private var showingSuggestions = false
    @State private var suggestions: [Profile] = []
    @State private var currentMentionQuery = ""
    @State private var isSearching = false
    @FocusState private var isTextFieldFocused: Bool
    
    @StateObject private var mentionService = MentionService.shared
    
    init(
        text: Binding<String>,
        placeholder: String = "Add a comment...",
        axis: Axis = .vertical,
        onSubmit: (() -> Void)? = nil
    ) {
        self._text = text
        self.placeholder = placeholder
        self.axis = axis
        self.onSubmit = onSubmit
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Text field
            TextField(placeholder, text: $text, axis: axis)
                .focused($isTextFieldFocused)
                .onChange(of: text) { newValue in
                    handleTextChange(newValue)
                }
                .onSubmit {
                    hideSuggestions()
                    onSubmit?()
                }
            
            // Suggestions dropdown
            if showingSuggestions {
                suggestionsList
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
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
        } else {
            hideSuggestions()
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
                print("Error searching users: \(error)")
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
        
        hideSuggestions()
        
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
        }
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