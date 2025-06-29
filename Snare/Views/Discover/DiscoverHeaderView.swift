import SwiftUI

struct DiscoverHeaderView: View {
    @ObservedObject var viewModel: DiscoverViewModel
    
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Discover")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Text("Find new music & friends")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                
                Spacer()
                
                Button(action: {
                    Task {
                        await viewModel.refreshContent()
                    }
                }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.black)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            
            // Search bar
            searchBar

            // Scope Picker
            Picker("Search Scope", selection: $viewModel.searchScope) {
                ForEach(DiscoverViewModel.SearchScope.allCases, id: \.self) { scope in
                    Text(scope.rawValue).tag(scope)
                }
            }
            .pickerStyle(SegmentedPickerStyle())
            .padding(.horizontal, 20)
        }
        .background(Color.white)
    }
    
    private var searchBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.gray)
                
                TextField("Search music, albums, artists...", text: $viewModel.searchText)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .onChange(of: viewModel.searchText) { newValue in
                        viewModel.showingSearch = !newValue.isEmpty
                        if !newValue.isEmpty {
                            viewModel.search(query: newValue)
                        }
                    }
                
                if !viewModel.searchText.isEmpty {
                    Button(action: {
                        viewModel.searchText = ""
                        viewModel.showingSearch = false
                        viewModel.searchResults = []
                        viewModel.userSearchResults = []
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundColor(.gray)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.gray.opacity(0.1))
            )
        }
        .padding(.horizontal, 20)
    }
} 