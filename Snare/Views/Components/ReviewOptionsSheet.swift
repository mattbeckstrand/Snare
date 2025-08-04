import SwiftUI

struct ReviewOptionsSheet: View {
    var isCurrentUserCreator: Bool
    var onDelete: () -> Void
    var onReport: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteAlert = false

    var body: some View {
        VStack {
            if isCurrentUserCreator {
                Button(role: .destructive) {
                    showDeleteAlert = true
                } label: {
                    Label("Delete Review", systemImage: "trash")
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .padding()
                .frame(maxWidth: .infinity)
            }
            
            Divider()

            Button {
                onReport()
                dismiss()
            } label: {
                Label("Report Review", systemImage: "exclamationmark.bubble")
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding()
            .frame(maxWidth: .infinity)
            
            Divider()

            Button(role: .cancel) {
                dismiss()
            } label: {
                Text("Cancel")
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding()
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .padding(.top)
        .presentationDetents([.height(isCurrentUserCreator ? 200 : 150)])
        .alert("Delete Review", isPresented: $showDeleteAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                onDelete()
                dismiss()
            }
        } message: {
            Text("Are you sure you want to delete this review? This action cannot be undone.")
        }
    }
} 