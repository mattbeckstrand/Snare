import SwiftUI

struct FriendProfileView: View {
    let userID: UUID

    var body: some View {
        UnifiedProfileView(userID: userID, isCurrentUser: false)
    }
} 