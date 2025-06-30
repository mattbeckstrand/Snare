import SwiftUI

struct FollowListView: View {
    let profiles: [Profile]
    let listType: ListType
    
    enum ListType {
        case followers
        case following
    }
    
    var body: some View {
        NavigationView {
            VStack {
                List(profiles) { profile in
                    NavigationLink(destination: UserProfileView(userID: UUID(uuidString: profile.id) ?? UUID())) {
                        UserRowView(user: profile)
                    }
                }
                .listStyle(PlainListStyle())
            }
            .navigationTitle(listType == .followers ? "Followers" : "Following")
        }
    }
} 
