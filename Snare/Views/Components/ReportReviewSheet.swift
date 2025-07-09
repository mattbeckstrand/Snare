import SwiftUI

struct ReportReviewSheet: View {
    let review: UserFavorite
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
    
    @StateObject private var reportService = ReportService.shared
    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        NavigationView {
            Form {
                if didSubmitSuccessfully {
                    successView
                } else {
                    reportForm
                }
            }
            .navigationTitle("Report Review")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(leading: Button("Cancel") {
                onDismiss()
            })
            .disabled(reportService.isSubmitting)
        }
    }

    @ViewBuilder
    private var reportForm: some View {
        Section(header: Text("Why are you reporting this review?")) {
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
                    if reportService.isSubmitting {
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
                    .font(.system(size: 60))
                    .foregroundColor(.green)
                
                Text("Report Submitted")
                    .font(.title2).bold()
                
                Text("Thank you for helping keep our community safe. Our moderation team will review your report.")
                    .font(.body)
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
        Task {
            do {
                guard let reviewId = UUID(uuidString: review.id) else {
                    submissionError = "Invalid review ID."
                    return
                }
                
                try await reportService.submitReport(
                    reviewId: reviewId,
                    reason: selectedReason.rawValue,
                    comments: comments.trimmingCharacters(in: .whitespacesAndNewlines)
                )
                didSubmitSuccessfully = true
            } catch {
                submissionError = "Failed to submit report. Please try again later."
            }
        }
    }
} 