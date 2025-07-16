import SwiftUI

struct FriendProfileView: View {
    let userID: UUID

    var body: some View {
        UserProfileView(userID: userID, showCustomNavBar: false)
    }
} 