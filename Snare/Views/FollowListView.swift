import SwiftUI

struct FollowListView: View {
    let profiles: [Profile]
    let listType: ListType
    
    enum ListType {
        case followers
        case following
    }
    
    var body: some View {
        VStack {
            List(profiles) { profile in
                NavigationLink(destination: UserProfileView(userID: UUID(uuidString: profile.id)!)) {
                    UserRowView(user: profile)
                }
            }
        }
        .navigationTitle(listType == .followers ? "Followers" : "Following")
    }
} 
