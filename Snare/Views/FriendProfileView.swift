import SwiftUI

struct FriendProfileView: View {
    let userID: UUID

    var body: some View {
        UserProfileView(userID: userID, showCustomNavBar: true)
            // Hide the container NavigationStack's bar so only the custom chevron bar shows
            .navigationBarHidden(true)
    }
} 