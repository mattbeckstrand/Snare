import SwiftUI

struct FriendsCarouselView: View {
    @ObservedObject private var friendsViewModel = FriendsViewModel.shared
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedProfileForNavigation: UUID? = nil
    @State private var showAllFriends = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Section header
            HStack {
                Text("People to Follow")
                    .appTextStyle(.sectionTitle)
                    .foregroundColor(.primary)
                
                Spacer()
                
                Button("See More") {
                    showAllFriends = true
                }
                .appTextStyle(.secondary)
                .foregroundColor(AppColors.accent)
            }
            .padding(.horizontal, 20)
            
            // Horizontal scroll of friend suggestions
            if friendsViewModel.isLoading && friendsViewModel.recommendedPeople.isEmpty {
                // Loading state
                HStack(spacing: 12) {
                    ForEach(0..<5, id: \.self) { _ in
                        VStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 35)
                                .fill(Color.gray.opacity(0.3))
                                .frame(width: 70, height: 70)
                            
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.gray.opacity(0.3))
                                .frame(width: 60, height: 12)
                        }
                    }
                }
                .padding(.horizontal, 20)
            } else if friendsViewModel.recommendedPeople.isEmpty {
                // Empty state
                VStack(spacing: 8) {
                    Image(systemName: "person.2")
                        .font(.system(size: 24))
                        .foregroundColor(.secondary)
                    
                    Text("No suggestions yet")
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
            } else {
                // Friend suggestions carousel
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
                        ForEach(friendsViewModel.recommendedPeople.prefix(10)) { person in
                            FriendSuggestionCard(
                                recommendedPerson: person,
                                onTap: {
                                    if let userId = UUID(uuidString: person.profile.id) {
                                        selectedProfileForNavigation = userId
                                    }
                                },
                                onFollow: {
                                    Task {
                                        if let userId = UUID(uuidString: person.profile.id) {
                                            try? await RelationshipService.shared.follow(userId: userId)
                                        }
                                    }
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
        .onAppear {
            Task {
                await friendsViewModel.loadInitialData()
            }
        }
        .fullScreenCover(item: $selectedProfileForNavigation) { profileId in
            UserProfileView(userID: profileId, showCustomNavBar: true)
                .environmentObject(authViewModel)
        }
        .sheet(isPresented: $showAllFriends) {
            FullFriendsView()
                .environmentObject(authViewModel)
        }
    }
}

struct FriendSuggestionCard: View {
    let recommendedPerson: RecommendedPerson
    let onTap: () -> Void
    let onFollow: () -> Void
    
    @State private var isFollowing = false
    
    var body: some View {
        VStack(spacing: 10) {
            // Profile picture
            ProfileAvatar(
                avatarUrl: recommendedPerson.profile.avatar_url,
                size: 70,
                userId: recommendedPerson.profile.id
            )
            .onTapGesture {
                onTap()
            }
            
            // Name
            VStack(spacing: 4) {
                Text(recommendedPerson.profile.displayName ?? recommendedPerson.profile.username ?? "Unknown")
                    .appTextStyle(.secondary)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .frame(width: 80)
                
                if let username = recommendedPerson.profile.username {
                    Text("@\(username)")
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .frame(width: 80)
                }
            }
            
            // Follow button
            Button(action: {
                isFollowing = true
                onFollow()
            }) {
                Text(isFollowing ? "Following" : "Follow")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(isFollowing ? .primary : .white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(isFollowing ? Color(.systemGray5) : Color.blue)
                    )
            }
            .disabled(isFollowing)
        }
        .frame(width: 100)
    }
}

struct FullFriendsView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            FriendsView()
                .navigationTitle("Find Friends")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Done") {
                            dismiss()
                        }
                    }
                }
        }
    }
}

#Preview {
    FriendsCarouselView()
        .environmentObject(AuthViewModel())
}