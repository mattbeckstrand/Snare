import SwiftUI

// MARK: - Mention Text Display Component
struct MentionText: View {
    let text: String
    let mentionedUsers: [Profile]
    let onMentionTapped: ((Profile) -> Void)?
    
    init(text: String, mentionedUsers: [Profile] = [], onMentionTapped: ((Profile) -> Void)? = nil) {
        self.text = text
        self.mentionedUsers = mentionedUsers
        self.onMentionTapped = onMentionTapped
    }
    
    var body: some View {
        Text(attributedText)
            .onTapGesture(coordinateSpace: .local) { location in
                handleTap(at: location)
            }
    }
    
    private var attributedText: AttributedString {
        var attributed = AttributedString(text)
        let usernameLookup = Dictionary(uniqueKeysWithValues: mentionedUsers.map { ($0.username ?? "", $0) })
        
        let pattern = #"@([a-zA-Z0-9_]{3,20})"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return attributed }
        
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        
        // Process matches in reverse order to maintain indices
        for match in matches.reversed() {
            guard let range = Range(match.range, in: text),
                  let usernameRange = Range(match.range(at: 1), in: text) else { continue }
            
            let username = String(text[usernameRange])
            
            if usernameLookup[username] != nil {
                // Convert to AttributedString range
                guard let attributedStart = AttributedString.Index(range.lowerBound, within: attributed),
                      let attributedEnd = AttributedString.Index(range.upperBound, within: attributed) else { continue }
                
                let attributedRange = attributedStart..<attributedEnd
                
                // Style the mention
                attributed[attributedRange].foregroundColor = .blue
                attributed[attributedRange].font = .system(.body, design: .default, weight: .medium)
                
                // Add custom attribute for tap handling
                attributed[attributedRange].link = URL(string: "mention://\(username)")
            }
        }
        
        return attributed
    }
    
    private func handleTap(at location: CGPoint) {
        // This is a simplified tap handler - in a real implementation,
        // you'd need more sophisticated text layout calculations
        // For now, we'll rely on the link attribute in AttributedString
    }
}

// MARK: - Simplified Text-Only Version + Song/Album Tag rendering
struct SimpleMentionText: View {
    let text: String
    let mentionedUsers: [Profile]
    let onMentionTapped: ((String) -> Void)?
    var onSongTapped: ((UUID) -> Void)? = nil
    var onAlbumTapped: ((UUID, String) -> Void)? = nil
    var onSongDisplayTapped: ((String) -> Void)? = nil
    
    init(
        text: String,
        mentionedUsers: [Profile],
        onMentionTapped: ((String) -> Void)? = nil,
        onSongTapped: ((UUID) -> Void)? = nil,
        onAlbumTapped: ((UUID, String) -> Void)? = nil,
        onSongDisplayTapped: ((String) -> Void)? = nil
    ) {
        self.text = text
        self.mentionedUsers = mentionedUsers
        self.onMentionTapped = onMentionTapped
        self.onSongTapped = onSongTapped
        self.onAlbumTapped = onAlbumTapped
        self.onSongDisplayTapped = onSongDisplayTapped
    }

    var body: some View {
        let attributed = buildAttributedString()
        return Text(attributed)
            .environment(\.openURL, OpenURLAction { url in
                switch url.scheme {
                case "snare-profile":
                    onMentionTapped?(url.host ?? "")
                    return .handled
                case "snare-song":
                    let display = url.query?.removingPercentEncoding
                    if let id = UUID(uuidString: url.host ?? "") {
                        onSongTapped?(id)
                        if let display { onSongDisplayTapped?(display) }
                    } else if let display {
                        onSongDisplayTapped?(display)
                    }
                    return .handled
                case "snare-album":
                    if let id = UUID(uuidString: url.host ?? "") {
                        let display = url.query?.removingPercentEncoding ?? ""
                        onAlbumTapped?(id, display)
                    }
                    return .handled
                default:
                    return .systemAction
                }
            })
    }
    
    private func buildAttributedString() -> AttributedString {
        var final = AttributedString("")
        let usernameLookup = Set(mentionedUsers.compactMap { $0.username })
        let pattern = #"(@[a-zA-Z0-9_]{3,20})|\$\[(.+?)\]\((song|album):([0-9a-fA-F\-]{36})\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return AttributedString(text)
        }
        var currentIndex = text.startIndex
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        for match in matches {
            guard let fullRange = Range(match.range, in: text) else { continue }
            if currentIndex < fullRange.lowerBound {
                final.append(AttributedString(String(text[currentIndex..<fullRange.lowerBound])))
            }
            if match.range(at: 1).location != NSNotFound, let mRange = Range(match.range(at: 1), in: text) {
                let mentionText = String(text[mRange])
                let username = String(mentionText.dropFirst())
                var piece = AttributedString(mentionText)
                if usernameLookup.contains(username) {
                    piece.link = URL(string: "snare-profile://\(username)")
                    piece.foregroundColor = .blue
                }
                final.append(piece)
            } else if match.range(at: 4).location != NSNotFound,
                      let typeRange = Range(match.range(at: 3), in: text),
                      let displayRange = Range(match.range(at: 2), in: text),
                      let idRange = Range(match.range(at: 4), in: text) {
                let display = String(text[displayRange])
                let type = String(text[typeRange])
                let idStr = String(text[idRange])
                var piece = AttributedString(display)
                if type == "song" {
                    let q = display.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                    piece.link = URL(string: "snare-song://\(idStr)?\(q)")
                } else {
                    let q = display.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                    piece.link = URL(string: "snare-album://\(idStr)?\(q)")
                }
                piece.foregroundColor = .blue
                final.append(piece)
            }
            currentIndex = fullRange.upperBound
        }
        if currentIndex < text.endIndex {
            final.append(AttributedString(String(text[currentIndex...])))
        }
        return final
    }
}

// MARK: - Supporting Types
private struct TextSegment {
    let id: UUID
    let text: String
    let isMention: Bool
    let songTag: SongToken?
    let albumTag: AlbumToken?
}

private struct SongToken {
    let display: String
    let id: UUID?
}

private struct AlbumToken {
    let display: String
    let id: UUID?
}

// MARK: - Preview
#Preview {
    VStack(alignment: .leading, spacing: 16) {
        MentionText(
            text: "Hey @joshbonham and @alice, check this out!",
            mentionedUsers: [
                Profile(id: "1", username: "joshbonham", display_name: "Josh Bonham", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil),
                Profile(id: "2", username: "alice", display_name: "Alice Smith", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil)
            ]
        ) { profile in
        }
        
        SimpleMentionText(
            text: "This is a @mention test with @invaliduser",
            mentionedUsers: [
                Profile(id: "1", username: "mention", display_name: "Valid User", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil)
            ]
        ) { username in
        }
    }
    .padding()
}