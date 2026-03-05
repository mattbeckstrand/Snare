import SwiftUI

/// The type of content being reported — drives which ReportService method is called.
enum ReportContentType {
    case review(id: UUID)
    case discovery(id: UUID)
    case comment(id: UUID)
    case user(id: UUID)
}

/// Unified report sheet that replaces ReportReviewSheet, ReportDiscoverySheet,
/// ReportCommentSheet, and ReportUserSheet.
struct ReportSheet: View {
    let contentType: ReportContentType
    var onDismiss: () -> Void

    enum ReportReason: String, CaseIterable, Identifiable {
        case spam = "Spam or Misleading"
        case harassment = "Harassment or Hate Speech"
        case nudity = "Nudity or Sexual Content"
        case violence = "Violent or Graphic Content"
        case other = "Other"

        var id: String { self.rawValue }
    }

    @State private var selectedReason: ReportReason = .spam
    @State private var comments: String = ""
    @State private var submissionError: String?
    @State private var didSubmitSuccessfully = false
    @State private var isSubmitting = false

    @Environment(\.dismiss) private var dismiss

    private var navigationTitle: String {
        switch contentType {
        case .review: return "Report Review"
        case .discovery: return "Report Discovery"
        case .comment: return "Report Comment"
        case .user: return "Report User"
        }
    }

    private var reasonPrompt: String {
        switch contentType {
        case .review: return "Why are you reporting this review?"
        case .discovery: return "Why are you reporting this discovery?"
        case .comment: return "Why are you reporting this comment?"
        case .user: return "Why are you reporting this user?"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if didSubmitSuccessfully {
                    successView
                } else {
                    reportForm
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(leading: Button("Cancel") {
                onDismiss()
            })
            .disabled(isSubmitting)
        }
    }

    @ViewBuilder
    private var reportForm: some View {
        Section(header: Text(reasonPrompt)) {
            Picker("Reason", selection: $selectedReason) {
                ForEach(ReportReason.allCases) { reason in
                    Text(reason.rawValue).tag(reason)
                }
            }
        }

        Section(header: Text("Additional Comments (Optional)")) {
            TextEditor(text: $comments)
                .frame(height: 100)
                .padding(4)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
        }

        if let error = submissionError {
            Section {
                Text(error)
                    .foregroundColor(.red)
            }
        }

        Section {
            Button(action: submitReport) {
                HStack {
                    Spacer()
                    if isSubmitting {
                        ProgressView()
                    } else {
                        Text("Submit Report")
                    }
                    Spacer()
                }
            }
            .tint(.red)
        }
    }

    @ViewBuilder
    private var successView: some View {
        Section {
            VStack(spacing: 20) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 48))
                    .foregroundColor(.green)

                Text("Report Submitted")
                    .font(.headline)

                Text("Thank you for helping keep our community safe. Our moderation team will review your report.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                Button("Done") {
                    onDismiss()
                }
                .padding(.top)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func submitReport() {
        submissionError = nil
        isSubmitting = true
        Task {
            do {
                let reason = selectedReason.rawValue
                let trimmedComments = comments.trimmingCharacters(in: .whitespacesAndNewlines)
                switch contentType {
                case .review(let id):
                    try await ReportService.shared.submitReport(
                        reviewId: id, reason: reason, comments: trimmedComments
                    )
                case .discovery(let id):
                    try await ReportService.shared.submitDiscoveryReport(
                        discoveryId: id, reason: reason, comments: trimmedComments
                    )
                case .comment(let id):
                    try await ReportService.shared.submitCommentReport(
                        commentId: id, reason: reason, comments: trimmedComments
                    )
                case .user(let id):
                    try await ReportService.shared.submitUserReport(
                        reportedUserId: id, reason: reason, comments: trimmedComments
                    )
                }
                await MainActor.run { didSubmitSuccessfully = true }
            } catch {
                await MainActor.run {
                    submissionError = "Failed to submit report. Please try again later."
                }
            }
            await MainActor.run { isSubmitting = false }
        }
    }
}
