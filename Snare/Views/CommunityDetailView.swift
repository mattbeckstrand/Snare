import SwiftUI

struct CommunityDetailView: View {
    let community: Community
    @StateObject private var viewModel: CommunityViewModel
    
    init(community: Community) {
        self.community = community
        _viewModel = StateObject(wrappedValue: CommunityViewModel(community: community))
    }
    
    var body: some View {
        VStack {
            // Community Header
            VStack(alignment: .leading, spacing: 12) {
                if let imageUrl = community.imageUrl {
                    AsyncImage(url: URL(string: imageUrl)) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(height: 200)
                            .clipped()
                    } placeholder: {
                        Rectangle()
                            .fill(Color.gray.opacity(0.2))
                            .frame(height: 200)
                    }
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    Text(community.name)
                        .font(.title)
                        .fontWeight(.bold)
                    
                    Text(community.description)
                        .font(.body)
                        .foregroundColor(.secondary)
                    
                    HStack {
                        Label("\(community.memberCount) members", systemImage: "person.3")
                        Spacer()
                        Label(community.type.rawValue.capitalized, systemImage: "tag")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
                .padding()
            }
            
            // Messages
            if viewModel.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = viewModel.error {
                VStack {
                    Text("Error loading messages")
                        .font(.headline)
                    Text(error.localizedDescription)
                        .font(.caption)
                        .foregroundColor(.red)
                    Button("Retry") {
                        Task {
                            await viewModel.fetchMessages()
                        }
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
                        .frame(width: 100)
                        .foregroundColor(.gray)
                    
                    Text("No messages yet")
                        .font(.headline)
                        .foregroundColor(.gray)
                    
                    Text("Be the first to start a conversation!")
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 16) {
                        ForEach(viewModel.messages) { message in
                            MessageView(message: message)
                                .padding(.horizontal)
                        }
                    }
                    .padding(.vertical)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.fetchMessages()
        }
    }
}

struct MessageView: View {
    let message: CommunityMessage
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // User Avatar
            if let user = message.user {
                AsyncImage(url: URL(string: user.avatarUrl ?? "")) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 40, height: 40)
                        .clipShape(Circle())
                } placeholder: {
                    Circle()
                        .fill(Color.gray.opacity(0.2))
                        .frame(width: 40, height: 40)
                }
            } else {
                Circle()
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 40, height: 40)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(message.user?.username ?? "Unknown User")
                        .font(.headline)
                    
                    Text(formatDate(message.timestamp))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Text(message.content)
                    .font(.body)
            }
            
            Spacer()
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .cornerRadius(12)
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
} 