import SwiftUI

struct PeopleToFollowListView: View {
    let recommendedPeople: [RecommendedPerson]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(recommendedPeople) { recommendedPerson in
                        EnhancedPersonCard(recommendedPerson: recommendedPerson)
                        
                        // Add divider between cards (except for last one)
                        if recommendedPerson.id != recommendedPeople.last?.id {
                            Divider()
                                .padding(.leading, 84) // Align with text content
                        }
                    }
                }
                .background(Color(.systemBackground))
                .cornerRadius(12)
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Suggested Followers")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { 
                        dismiss() 
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

#Preview {
    let sampleProfile1 = Profile(
        id: "123",
        username: "johndoe",
        first_name: "John",
        last_name: "Doe",
        avatar_url: nil,
        bio: "Music lover and curator",
        created_at: nil,
        theme_preference: nil,
        notification_settings: nil,
        privacy_settings: nil,
        website_links: nil,
        name: nil,
        provider: nil,
        password: nil
    )
    
    let sampleProfile2 = Profile(
        id: "456",
        username: "janedoe",
        first_name: "Jane",
        last_name: "Doe",
        avatar_url: nil,
        bio: "Indie rock enthusiast",
        created_at: nil,
        theme_preference: nil,
        notification_settings: nil,
        privacy_settings: nil,
        website_links: nil,
        name: nil,
        provider: nil,
        password: nil
    )
    
    let sampleRecommendations = [
        RecommendedPerson(
            profile: sampleProfile1,
            context: .popularCurator,
            contextDetails: "2.5k followers"
        ),
        RecommendedPerson(
            profile: sampleProfile2,
            context: .mutualFriends,
            contextDetails: "3 mutual friends"
        )
    ]
    
    return PeopleToFollowListView(recommendedPeople: sampleRecommendations)
}