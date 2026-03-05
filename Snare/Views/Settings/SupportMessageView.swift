import SwiftUI

struct SupportMessageView: View {
    let subject: String
    let placeholder: String
    @State private var message: String = ""
    @Environment(\.dismiss) private var dismiss
    @State private var showSuccess = false
    @State private var submitting = false
    @State private var submitError: String?

    var body: some View {
        VStack {
            TextEditor(text: $message)
                .tint(.blue)
                .padding()
                .frame(maxHeight: 300)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.3)))
                .onAppear { if message.isEmpty { message = "" } }
                .background(
                    Text(message.isEmpty ? placeholder : "")
                        .foregroundColor(.gray)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 16)
                        .opacity(message.isEmpty ? 0.6 : 0)
                    , alignment: .topLeading
                )

            Button {
                Task { await submit() }
            } label: {
                if submitting {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .cornerRadius(8)
                } else {
                    Text("Submit")
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray : Color.blue)
                        .cornerRadius(8)
                }
            }
            .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || submitting)
            .padding(.top, 20)
            Spacer()
        }
        .padding()
        .navigationTitle(subject)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Thank You", isPresented: $showSuccess) {
            Button("Close") { dismiss() }
        } message: {
            Text("Your message has been sent successfully.")
        }
        .alert("Error", isPresented: Binding<Bool>(get: { submitError != nil }, set: { _ in submitError = nil })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(submitError ?? "Unknown error")
        }
    }

    private func submit() async {
        submitting = true
        do {
            try await FeedbackService.shared.submit(subject: subject, message: message)
            showSuccess = true
        } catch {
            submitError = error.localizedDescription
        }
        submitting = false
    }
}

#Preview {
    NavigationStack {
        SupportMessageView(subject: "Contact Support", placeholder: "Describe your issue...")
    }
} 