import SwiftUI

struct DiscoveryOptionsSheet: View {
    var isCurrentUserCreator: Bool
    var onDelete: () -> Void
    var onReport: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack {
            if isCurrentUserCreator {
                Button(role: .destructive) {
                    onDelete()
                    dismiss()
                } label: {
                    Label("Delete Post", systemImage: "trash")
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .padding()
                .frame(maxWidth: .infinity)
            } else {
            }
            
            Divider()

            Button {
                onReport()
                dismiss()
            } label: {
                Label("Report Post", systemImage: "exclamationmark.bubble")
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

    }
} 
