import SwiftUI

struct FriendsView: View {
    @ObservedObject private var viewModel = FriendsViewModel.shared
    @State private var showAllSuggested = false
    
    var body: some View {
        NavigationView {
            List {
                if viewModel.isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity, alignment: .center)
                } else if let error = viewModel.errorMessage {
                    Text(error)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                // Popular Users Section (Carousel)
                if !viewModel.popularTastemakers.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        SectionHeaderView(title: "People to Follow")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 16) {
                                ForEach(viewModel.popularTastemakers.prefix(10)) { tastemaker in
                                    NavigationLink(destination: ProfileNavigationHelper.profileView(for: UUID(uuidString: tastemaker.profile.id) ?? UUID())) {
                                        TastemakerCardView(tastemaker: tastemaker)
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    .padding(.vertical, 8)
                    .listRowInsets(EdgeInsets())
                }

                // Contacts Section
                if !viewModel.contactProfiles.isEmpty {
                    Section(header: Text("Your Contacts on Snare")) {
                        ForEach(viewModel.contactProfiles) { profile in
                            NavigationLink(destination: ProfileNavigationHelper.profileView(for: UUID(uuidString: profile.id) ?? UUID())) {
                                UserRowView(user: profile)
                            }
                        }
                    }
                }

                // Suggested Section
                if !viewModel.suggestedProfiles.isEmpty {
                    Section(header: Text("Suggested For You")) {
                        ForEach(viewModel.suggestedProfiles.prefix(4)) { profile in
                            NavigationLink(destination: ProfileNavigationHelper.profileView(for: UUID(uuidString: profile.id) ?? UUID())) {
                                UserRowView(user: profile)
                            }
                        }
                        if viewModel.suggestedProfiles.count > 4 {
                            Button(action: { showAllSuggested = true }) {
                                HStack {
                                    Spacer()
                                    Text("See More")
                                        .fontWeight(.semibold)
                                    Spacer()
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(PlainListStyle())
            .navigationTitle("Friends")
            .refreshable {
                await viewModel.refreshAll()
            }
            .sheet(isPresented: $showAllSuggested) {
                SuggestedFriendsListView(profiles: viewModel.suggestedProfiles)
            }
            .onAppear {
                Task {
                    await viewModel.loadInitialData()
                }
            }
        }
    }
}

#Preview {
    FriendsView()
        .environmentObject(AuthViewModel())
} 