import SwiftUI

struct AdminScenariosView: View {
    var body: some View {
        VStack(spacing: 16) {
            Text("Admin Dashboard")
                .font(.largeTitle.bold())
            Text("System/admin scenarios have been removed. Scenarios are now user-created posts and appear only in Discover.")
                .appTextStyle(.secondary)
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
                .padding(.horizontal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
        .navigationTitle("Admin Dashboard")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack { AdminScenariosView() }
}


