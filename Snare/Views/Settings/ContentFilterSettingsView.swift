import SwiftUI

struct ContentFilterSettingsView: View {
    @State private var testText = ""
    @State private var filterResult: FilterResult?
    @State private var showingTestResult = false
    
    var body: some View {
        List {
            Section("Content Filtering") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("How It Works")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    Text("Snare automatically filters inappropriate content before it's posted. This includes:")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        FilterFeatureRow(
                            icon: "exclamationmark.triangle.fill",
                            title: "Profanity & Inappropriate Language",
                            description: "Automatically detects and blocks offensive words"
                        )
                        
                        FilterFeatureRow(
                            icon: "repeat.circle.fill",
                            title: "Spam Detection",
                            description: "Identifies repetitive or spam-like content"
                        )
                        
                        FilterFeatureRow(
                            icon: "textformat.abc.dottedunderline",
                            title: "Excessive Capitalization",
                            description: "Prevents shouting with all caps"
                        )
                        
                        FilterFeatureRow(
                            icon: "character.count",
                            title: "Content Length Limits",
                            description: "Reviews limited to 1000 characters"
                        )
                    }
                }
                .padding(.vertical, 8)
            }
            
            Section("Test Content Filter") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Try the Filter")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    Text("Test how the content filter works with your own text:")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    TextField("Enter text to test...", text: $testText, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(3...6)
                    
                    Button("Test Content") {
                        testContent()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(testText.isEmpty)
                }
                .padding(.vertical, 8)
            }
            
            Section("Filter Examples") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("What Gets Filtered")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        FilterExampleRow(
                            example: "This is a great album!",
                            result: "✅ Allowed",
                            color: .green
                        )
                        
                        FilterExampleRow(
                            example: "This album is f***ing amazing!",
                            result: "❌ Blocked - Profanity",
                            color: .red
                        )
                        
                        FilterExampleRow(
                            example: "BUY NOW CLICK HERE FREE MONEY",
                            result: "❌ Blocked - Spam",
                            color: .red
                        )
                        
                        FilterExampleRow(
                            example: "THIS IS THE BEST ALBUM EVER!!!",
                            result: "❌ Blocked - Excessive caps",
                            color: .red
                        )
                        
                        FilterExampleRow(
                            example: "Great song, really enjoyed it.",
                            result: "✅ Allowed",
                            color: .green
                        )
                    }
                }
                .padding(.vertical, 8)
            }
            
            Section("Community Guidelines") {
                NavigationLink("View Full Guidelines") {
                    CommunityGuidelinesView()
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("Remember")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    Text("Content filtering is just one part of keeping our community safe. Please also:")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("• Report inappropriate content you see")
                        Text("• Be respectful to other users")
                        Text("• Follow our community guidelines")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
                .padding(.vertical, 8)
            }
        }
        .navigationTitle("Content Filtering")
        .navigationBarTitleDisplayMode(.large)
        .alert("Filter Test Result", isPresented: $showingTestResult) {
            Button("OK") { }
        } message: {
            if let result = filterResult {
                if result.isAppropriate {
                    Text("✅ Content is appropriate and would be allowed.")
                } else {
                    Text("❌ Content would be blocked: \(result.reason ?? "Unknown reason")")
                }
            }
        }
    }
    
    private func testContent() {
        let result = ContentFilterService.shared.filterContent(testText)
        filterResult = result
        showingTestResult = true
    }
}

// MARK: - Supporting Views

struct FilterFeatureRow: View {
    let icon: String
    let title: String
    let description: String
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(.accentColor)
                .frame(width: 24)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                Text(description)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
}

struct FilterExampleRow: View {
    let example: String
    let result: String
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(example)
                .font(.subheadline)
                .italic()
            
            Text(result)
                .font(.caption)
                .fontWeight(.medium)
                .foregroundColor(color)
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    NavigationStack {
        ContentFilterSettingsView()
    }
} 