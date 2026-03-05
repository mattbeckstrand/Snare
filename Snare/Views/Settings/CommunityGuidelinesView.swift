import SwiftUI

struct CommunityGuidelinesView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Header
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Community Guidelines")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                        
                        Text("Help us keep Snare a welcoming place for music lovers")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .padding(.bottom, 10)
                    
                    // Guidelines
                    VStack(alignment: .leading, spacing: 16) {
                        GuidelineSection(
                            title: "Be Respectful",
                            description: "Treat others with kindness and respect. Everyone has different musical tastes and opinions.",
                            icon: "heart.fill"
                        )
                        
                        GuidelineSection(
                            title: "No Harassment or Hate Speech",
                            description: "We don't tolerate harassment, bullying, hate speech, or discrimination of any kind.",
                            icon: "exclamationmark.triangle.fill"
                        )
                        
                        GuidelineSection(
                            title: "Keep It Music-Related",
                            description: "Share your thoughts about music, artists, and albums. Off-topic content may be removed.",
                            icon: "music.note"
                        )
                        
                        GuidelineSection(
                            title: "No Spam or Self-Promotion",
                            description: "Don't post repetitive content, spam, or excessive self-promotion.",
                            icon: "megaphone.fill"
                        )
                        
                        GuidelineSection(
                            title: "Respect Copyright",
                            description: "Don't post copyrighted content without permission. Share your own thoughts and opinions.",
                            icon: "c.circle.fill"
                        )
                        
                        GuidelineSection(
                            title: "No Inappropriate Content",
                            description: "Keep content appropriate for all ages. No explicit language, violence, or adult content.",
                            icon: "eye.slash.fill"
                        )
                    }
                    
                    // Consequences
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Consequences")
                            .font(.headline)
                            .fontWeight(.semibold)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            ConsequenceRow(
                                level: "Warning",
                                description: "First violation - content removed with explanation"
                            )
                            
                            ConsequenceRow(
                                level: "Temporary Ban",
                                description: "Repeated violations - 24-72 hour suspension"
                            )
                            
                            ConsequenceRow(
                                level: "Permanent Ban",
                                description: "Severe or repeated violations - permanent account removal"
                            )
                        }
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                    
                    // Reporting
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Reporting Violations")
                            .font(.headline)
                            .fontWeight(.semibold)
                        
                        Text("If you see content that violates these guidelines:")
                            .font(.subheadline)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            ReportStepRow(
                                number: "1",
                                description: "Use the report button on the content"
                            )
                            
                            ReportStepRow(
                                number: "2",
                                description: "Select the appropriate reason"
                            )
                            
                            ReportStepRow(
                                number: "3",
                                description: "Add any additional details"
                            )
                            
                            ReportStepRow(
                                number: "4",
                                description: "Our moderation team will review within 24 hours"
                            )
                        }
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                    
                    // Contact
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Questions or Appeals")
                            .font(.headline)
                            .fontWeight(.semibold)
                        
                        Text("If you have questions about these guidelines or want to appeal a moderation decision, contact us at:")
                            .font(.subheadline)
                        
                        Text("snaretestflight@gmail.com")
                            .font(.subheadline)
                            .foregroundColor(.accentColor)
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                }
                .padding()
            }
            .navigationTitle("Community Guidelines")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("Done") {
                dismiss()
            })
        }
    }
}

// MARK: - Supporting Views

struct GuidelineSection: View {
    let title: String
    let description: String
    let icon: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(.accentColor)
                .frame(width: 24)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .fontWeight(.semibold)
                
                Text(description)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
    }
}

struct ConsequenceRow: View {
    let level: String
    let description: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(level)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundColor(.accentColor)
                .frame(width: 80, alignment: .leading)
            
            Text(description)
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
    }
}

struct ReportStepRow: View {
    let number: String
    let description: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.caption)
                .fontWeight(.bold)
                .foregroundColor(.white)
                .frame(width: 20, height: 20)
                .background(Color.accentColor)
                .clipShape(Circle())
            
            Text(description)
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
    }
}

#Preview {
    CommunityGuidelinesView()
} 