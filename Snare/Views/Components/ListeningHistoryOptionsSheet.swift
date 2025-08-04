import SwiftUI

struct ListeningHistoryOptionsSheet: View {
    let profile: Profile?
    var onDismiss: () -> Void
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showEditHistoryView = false

    var body: some View {
        VStack {
            Button {
                showEditHistoryView = true
            } label: {
                Label("Edit Listening History", systemImage: "pencil")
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
        .presentationDetents([.height(150)])
        .onAppear {
        }
        .fullScreenCover(isPresented: $showEditHistoryView) {
            if let profile = profile {
                ListeningHistoryEditView(
                    profile: profile,
                    mode: .limited
                )
                .environmentObject(authViewModel)
            }
        }
        .onChange(of: showEditHistoryView) { isShowing in
            if !isShowing {
                // When the edit view is dismissed, also dismiss this options sheet
                dismiss()
            }
        }
    }
} 