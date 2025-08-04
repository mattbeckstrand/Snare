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

// MARK: - Simplified Text-Only Version
struct SimpleMentionText: View {
    let text: String
    let mentionedUsers: [Profile]
    let onMentionTapped: ((String) -> Void)?
    
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(textSegments, id: \.id) { segment in
                if segment.isMention {
                    Button(action: {
                        onMentionTapped?(segment.text)
                    }) {
                        Text(segment.text)
                            .foregroundColor(.blue)
                            .font(.system(.body, design: .default, weight: .medium))
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    Text(segment.text)
                        .foregroundColor(.primary)
                }
            }
        }
    }
    
    private var textSegments: [TextSegment] {
        var segments: [TextSegment] = []
        var currentIndex = text.startIndex
        let usernameLookup = Dictionary(uniqueKeysWithValues: mentionedUsers.map { ($0.username ?? "", $0) })
        
        let pattern = #"@([a-zA-Z0-9_]{3,20})"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return [TextSegment(id: UUID(), text: text, isMention: false)]
        }
        
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        
        for match in matches {
            // Add text before the mention
            if let range = Range(match.range, in: text) {
                if currentIndex < range.lowerBound {
                    let beforeText = String(text[currentIndex..<range.lowerBound])
                    if !beforeText.isEmpty {
                        segments.append(TextSegment(id: UUID(), text: beforeText, isMention: false))
                    }
                }
                
                // Add the mention
                let mentionText = String(text[range])
                if let usernameRange = Range(match.range(at: 1), in: text) {
                    let username = String(text[usernameRange])
                    let isMention = usernameLookup[username] != nil
                    segments.append(TextSegment(id: UUID(), text: mentionText, isMention: isMention))
                }
                
                currentIndex = range.upperBound
            }
        }
        
        // Add remaining text after the last mention
        if currentIndex < text.endIndex {
            let remainingText = String(text[currentIndex...])
            if !remainingText.isEmpty {
                segments.append(TextSegment(id: UUID(), text: remainingText, isMention: false))
            }
        }
        
        return segments.isEmpty ? [TextSegment(id: UUID(), text: text, isMention: false)] : segments
    }
}

// MARK: - Supporting Types
private struct TextSegment {
    let id: UUID
    let text: String
    let isMention: Bool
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
            print("Tapped mention: \(profile.username ?? "")")
        }
        
        SimpleMentionText(
            text: "This is a @mention test with @invaliduser",
            mentionedUsers: [
                Profile(id: "1", username: "mention", display_name: "Valid User", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil)
            ]
        ) { username in
            print("Tapped: \(username)")
        }
    }
    .padding()
}