import SwiftUI

struct SuggestedFriendsListView: View {
    let profiles: [Profile]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(profiles) { profile in
                NavigationLink(destination: ProfileNavigationHelper.profileView(for: UUID(uuidString: profile.id) ?? UUID())) {
                    UserRowView(user: profile)
                }
            }
            .navigationTitle("Suggested Friends")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    SuggestedFriendsListView(profiles: [])
} 