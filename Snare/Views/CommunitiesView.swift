import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class CommunitiesViewModel: ObservableObject {
    @Published var communities: [Community] = []
    @Published var isLoading = false
    @Published var error: Error?
    @Published var searchText = ""
    @Published var selectedFilter: CommunityFilter = .all
    
    private var cancellables = Set<AnyCancellable>()
    
    func fetchCommunities() async {
        isLoading = true
        error = nil
        
        do {
            let fetchedCommunities = try await MainActor.run { SupabaseService.shared }.fetchCommunitiesAsync()
            communities = fetchedCommunities
        } catch {
            self.error = error
        }
        
        isLoading = false
    }
}

struct CommunitiesView: View {
    @StateObject private var viewModel = CommunitiesViewModel()
    @State private var searchText = ""
    @State private var selectedCommunityType: CommunityType? = nil
    
    // Add helper properties for system backgrounds
    private var systemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.systemBackground)
        #else
        return Color(.windowBackgroundColor)
        #endif
    }
    
    private var secondarySystemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.secondarySystemBackground)
        #else
        return Color(.controlBackgroundColor)
        #endif
    }
    
    private var filteredCommunities: [Community] {
        var filtered = viewModel.communities
        
        if !searchText.isEmpty {
            filtered = filtered.filter { $0.name.lowercased().contains(searchText.lowercased()) }
        }
        
        if let type = selectedCommunityType {
            filtered = filtered.filter { $0.type == type }
        }
        
        return filtered
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Search bar
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.gray)
                    
                    TextField("Search communities", text: $searchText)
                    
                    if !searchText.isEmpty {
                        Button(action: {
                            searchText = ""
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.gray)
                        }
                    }
                }
                .padding()
                .background(secondarySystemBackground)
                .cornerRadius(10)
                .padding(.horizontal)
                .padding(.top, 8)
                
                // Filter buttons
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        Button(action: {
                            selectedCommunityType = nil
                        }) {
                            Text("All")
                                .fontWeight(selectedCommunityType == nil ? .bold : .regular)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 16)
                                .background(selectedCommunityType == nil ? Color.purple : secondarySystemBackground)
                                .foregroundColor(selectedCommunityType == nil ? .white : .primary)
                                .cornerRadius(20)
                        }
                        
                        ForEach([CommunityType.artist, .album, .genre, .custom], id: \.self) { type in
                            Button(action: {
                                selectedCommunityType = type
                            }) {
                                Text(type.rawValue.capitalized)
                                    .fontWeight(selectedCommunityType == type ? .bold : .regular)
                                    .padding(.vertical, 8)
                                    .padding(.horizontal, 16)
                                    .background(selectedCommunityType == type ? Color.purple : secondarySystemBackground)
                                    .foregroundColor(selectedCommunityType == type ? .white : .primary)
                                    .cornerRadius(20)
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }
                
                // Communities List
                ZStack {
                    if viewModel.isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let error = viewModel.error {
                        VStack {
                            Text("Error loading communities")
                                .font(.headline)
                            Text(error.localizedDescription)
                                .font(.caption)
                                .foregroundColor(.red)
                            Button("Retry") {
                                Task {
                                    await viewModel.fetchCommunities()
                                }
                            }
                            .padding()
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(8)
                        }
                        .padding()
                    } else if filteredCommunities.isEmpty {
                        VStack(spacing: 20) {
                            Image(systemName: "person.3.sequence")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 100)
                                .foregroundColor(.gray)
                            
                            Text("No communities found")
                                .font(.headline)
                                .foregroundColor(.gray)
                            
                            if !searchText.isEmpty || selectedCommunityType != nil {
                                Text("Try adjusting your filters")
                                    .foregroundColor(.gray)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 16) {
                                ForEach(filteredCommunities) { community in
                                    NavigationLink(destination: CommunityDetailView(community: community)) {
                                        CommunityCard(community: community)
                                            .padding(.horizontal)
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                }
                            }
                            .padding(.vertical)
                        }
                    }
                }
            }
            .navigationTitle("Communities")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: {
                        // TODO: Create new community
                    }) {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .onAppear {
            Task {
                await viewModel.fetchCommunities()
            }
        }
    }
}

#Preview {
    CommunitiesView()
        .environmentObject(AuthViewModel())
} 