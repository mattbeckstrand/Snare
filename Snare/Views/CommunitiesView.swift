import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

class CommunitiesViewModel: ObservableObject, @unchecked Sendable {
    @Published var communities: [Community] = []
    @Published var isLoading = false
    @Published var error: String?
    
    private let supabaseService = SupabaseService.shared
    private var cancellables = Set<AnyCancellable>()
    
    func fetchCommunities() {
        isLoading = true
        error = nil
        
        Task {
            do {
                let communities = try await withCheckedThrowingContinuation { continuation in
                    supabaseService.fetchCommunities()
                        .sink(receiveCompletion: { completion in
                            if case .failure(let error) = completion {
                                continuation.resume(throwing: error)
                            }
                        }, receiveValue: { value in
                            continuation.resume(returning: value)
                        })
                        .store(in: &self.cancellables)
                }
                
                DispatchQueue.main.async { [weak self] in
                    self?.communities = communities
                    self?.isLoading = false
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.error = error.localizedDescription
                    self?.isLoading = false
                }
            }
        }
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
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                            Button("Retry") {
                                viewModel.fetchCommunities()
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
            viewModel.fetchCommunities()
        }
    }
}

struct CommunityCard: View {
    let community: Community
    
    // Add helper properties for system backgrounds
    private var secondarySystemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.secondarySystemBackground)
        #else
        return Color(.controlBackgroundColor)
        #endif
    }
    
    var body: some View {
        HStack(spacing: 16) {
            // Community image
            if let imageUrl = community.imageUrl, let url = URL(string: imageUrl) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color.gray
                }
                .frame(width: 70, height: 70)
                .cornerRadius(10)
            } else {
                Image(systemName: communityIcon(for: community.type))
                    .resizable()
                    .scaledToFit()
                    .padding(15)
                    .frame(width: 70, height: 70)
                    .background(Color.purple.opacity(0.2))
                    .foregroundColor(.purple)
                    .cornerRadius(10)
            }
            
            // Community info
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(community.name)
                        .font(.headline)
                    
                    Spacer()
                    
                    // Community type badge
                    Text(community.type.rawValue.capitalized)
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(communityTypeColor(for: community.type).opacity(0.2))
                        .foregroundColor(communityTypeColor(for: community.type))
                        .cornerRadius(10)
                }
                
                Text(community.description)
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .lineLimit(2)
                
                HStack {
                    Image(systemName: "person.2")
                        .font(.caption)
                        .foregroundColor(.gray)
                    
                    Text("\(community.memberCount) members")
                        .font(.caption)
                        .foregroundColor(.gray)
                    
                    Spacer()
                    
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.gray)
                }
                .padding(.top, 4)
            }
        }
        .padding()
        .background(secondarySystemBackground)
        .cornerRadius(12)
    }
    
    private func communityIcon(for type: CommunityType) -> String {
        switch type {
        case .artist:
            return "music.mic"
        case .album:
            return "square.stack"
        case .genre:
            return "music.note.list"
        case .custom:
            return "person.3"
        }
    }
    
    private func communityTypeColor(for type: CommunityType) -> Color {
        switch type {
        case .artist:
            return .purple
        case .album:
            return .blue
        case .genre:
            return .green
        case .custom:
            return .orange
        }
    }
}

struct CommunityDetailView: View {
    let community: Community
    @StateObject private var viewModel = CommunityDetailViewModel()
    @State private var messageText = ""
    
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
    
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 16) {
                    // Community header
                    communityHeader
                    
                    Divider()
                    
                    // Messages
                    if viewModel.isLoading {
                        ProgressView()
                            .padding()
                    } else if let error = viewModel.error {
                        VStack {
                            Text("Error loading messages")
                                .font(.headline)
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                            Button("Retry") {
                                viewModel.fetchMessages(communityID: community.id)
                            }
                            .padding()
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(8)
                        }
                        .padding()
                    } else if viewModel.messages.isEmpty {
                        VStack(spacing: 20) {
                            Image(systemName: "bubble.left.and.bubble.right")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 80)
                                .foregroundColor(.gray)
                                .padding()
                            
                            Text("No messages yet")
                                .font(.headline)
                            
                            Text("Be the first to start a conversation!")
                                .font(.subheadline)
                                .foregroundColor(.gray)
                        }
                        .padding(.top, 40)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 16) {
                            ForEach(viewModel.messages) { message in
                                MessageView(message: message)
                            }
                        }
                        .padding(.horizontal)
                    }
                }
            }
            
            // Message input bar
            HStack {
                TextField("Say something...", text: $messageText)
                    .padding(10)
                    .background(secondarySystemBackground)
                    .cornerRadius(20)
                    .padding(.leading)
                
                Button(action: {
                    viewModel.sendMessage(communityID: community.id, content: messageText)
                    messageText = ""
                }) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 30))
                        .foregroundColor(.blue)
                }
                .padding(.trailing)
                .disabled(messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.vertical, 8)
            .background(systemBackground)
        }
        .navigationTitle(community.name)
        .onAppear {
            viewModel.fetchMessages(communityID: community.id)
        }
    }
    
    private var communityHeader: some View {
        VStack(spacing: 16) {
            // Community image
            if let imageUrl = community.imageUrl, let url = URL(string: imageUrl) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color.gray
                }
                .frame(width: 100, height: 100)
                .cornerRadius(12)
            } else {
                Image(systemName: communityTypeIcon(for: community.type))
                    .resizable()
                    .scaledToFit()
                    .padding(20)
                    .frame(width: 100, height: 100)
                    .background(Color.purple.opacity(0.2))
                    .foregroundColor(.purple)
                    .cornerRadius(12)
            }
            
            // Community info
            Text(community.name)
                .font(.title2)
                .fontWeight(.bold)
            
            Text(community.description)
                .font(.body)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            HStack(spacing: 24) {
                VStack {
                    Text("\(community.memberCount)")
                        .font(.headline)
                    Text("Members")
                        .font(.caption)
                        .foregroundColor(.gray)
                }
                
                VStack {
                    Text("\(viewModel.messages.count)")
                        .font(.headline)
                    Text("Messages")
                        .font(.caption)
                        .foregroundColor(.gray)
                }
            }
            .padding(.top, 4)
            
            Button(action: {
                // TODO: Join community
            }) {
                Text("Join Community")
                    .fontWeight(.semibold)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 30)
                    .background(Color.purple)
                    .foregroundColor(.white)
                    .cornerRadius(20)
            }
            .padding(.top, 8)
        }
        .padding()
    }
    
    private func communityTypeIcon(for type: CommunityType) -> String {
        switch type {
        case .artist:
            return "music.mic"
        case .album:
            return "square.stack"
        case .genre:
            return "music.note.list"
        case .custom:
            return "person.3"
        }
    }
}

class CommunityDetailViewModel: ObservableObject, @unchecked Sendable {
    @Published var isLoading = false
    @Published var messages: [CommunityMessage] = []
    @Published var error: String? = nil
    
    private let supabaseService = SupabaseService.shared
    private var cancellables = Set<AnyCancellable>()
    
    func fetchMessages(communityID: String) {
        isLoading = true
        error = nil
        
        supabaseService.fetchCommunityMessages(communityID: communityID)
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { [weak self] completion in
                self?.isLoading = false
                if case .failure(let error) = completion {
                    self?.error = error.localizedDescription
                }
            }, receiveValue: { [weak self] messages in
                self?.messages = messages
            })
            .store(in: &cancellables)
    }
    
    func sendMessage(communityID: String, content: String) {
        supabaseService.sendMessage(communityID: communityID, content: content)
            .sink(receiveCompletion: { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.error = error.localizedDescription
                } else {
                    // Refresh messages after sending
                    self?.fetchMessages(communityID: communityID)
                }
            }, receiveValue: { _ in })
            .store(in: &cancellables)
    }
}

struct MessageView: View {
    let message: CommunityMessage
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // User avatar
            if let user = message.user, let avatarUrl = user.avatarUrl, let url = URL(string: avatarUrl) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 36, height: 36)
                } placeholder: {
                    Color.gray.opacity(0.3)
                }
                .frame(width: 36, height: 36)
                .clipShape(Circle())
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(message.userID)
                        .font(.headline)
                    
                    Text(message.content)
                        .font(.body)
                    
                    Text(formatDate(message.timestamp))
                        .font(.caption)
                        .foregroundColor(.gray)
                }
                
                Spacer()
            }
        }
        .padding(.vertical, 4)
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

#Preview {
    CommunitiesView()
        .environmentObject(AuthViewModel())
} 