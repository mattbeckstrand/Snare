import SwiftUI

struct ReportUserSheet: View {
    let reportedUserId: UUID
    @State private var reason = ""
    @State private var comments = ""
    @State private var isSubmitting = false
    @State private var submissionError: String?
    @State private var submissionSuccess = false
    @Environment(\.dismiss) private var dismiss

    private let reportReasons = [
        "Spam",
        "Harassment or hate speech",
        "Impersonation or identity theft",
        "Inappropriate content",
        "Other"
    ]

    var body: some View {
        NavigationView {
            Form {
                if submissionSuccess {
                    successView
                } else {
                    reportForm
                }
            }
            .navigationTitle("Report User")
            .navigationBarItems(leading: Button("Cancel") { dismiss() })
            .disabled(isSubmitting)
        }
    }

    private var reportForm: some View {
        Section {
            Picker("Reason", selection: $reason) {
                ForEach(reportReasons, id: \.self) {
                    Text($0)
                }
            }
            .pickerStyle(MenuPickerStyle())

            TextField("Additional comments (optional)", text: $comments)
                .frame(height: 100)

            if let error = submissionError {
                Text(error)
                    .foregroundColor(.red)
            }

            Button(action: submitReport) {
                if isSubmitting {
                    ProgressView()
                } else {
                    Text("Submit Report")
                }
            }
            .disabled(reason.isEmpty)
        }
    }

    private var successView: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.circle.fill")
                .font(.largeTitle)
                .foregroundColor(.green)
            Text("Report Submitted")
                .font(.headline)
            Text("Thank you for your feedback. We will review your report shortly.")
                .multilineTextAlignment(.center)
            Button("Done") {
                dismiss()
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func submitReport() {
        isSubmitting = true
        submissionError = nil

        Task {
            do {
                try await ReportService.shared.submitUserReport(
                    reportedUserId: reportedUserId,
                    reason: reason,
                    comments: comments
                )
                await MainActor.run {
                    submissionSuccess = true
                }
            } catch {
                await MainActor.run {
                    submissionError = "Failed to submit report: \(error.localizedDescription)"
                }
            }
            await MainActor.run {
                isSubmitting = false
            }
        }
    }
}
