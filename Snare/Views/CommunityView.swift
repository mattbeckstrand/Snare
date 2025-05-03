import SwiftUI

@MainActor
class CommunityViewModel: ObservableObject {
    @Published var messages: [CommunityMessage] = []
    @Published var isLoading = false
    @Published var error: Error?
    let community: Community
    
    private let supabaseService = SupabaseService.shared
    
    init(community: Community) {
        self.community = community
    }
    
    func fetchMessages() async {
        isLoading = true
        error = nil
        
        do {
            messages = try await supabaseService.fetchMessagesAsync(communityID: community.id)
        } catch {
            self.error = error
        }
        
        isLoading = false
    }
    
    func sendMessage(_ text: String) async {
        do {
            try await supabaseService.sendMessageAsync(communityID: community.id, content: text)
            await fetchMessages()
        } catch {
            self.error = error
        }
    }
    
    // ... existing code ...
}

struct CommunityView: View {
    @StateObject private var viewModel: CommunityViewModel
    @State private var messageText = ""
    
    init(community: Community) {
        _viewModel = StateObject(wrappedValue: CommunityViewModel(community: community))
    }
    
    var body: some View {
        VStack {
            if viewModel.isLoading {
                ProgressView()
            } else if let error = viewModel.error {
                VStack {
                    Text("Error: \(error.localizedDescription)")
                    Button("Retry") {
                        Task {
                            await viewModel.fetchMessages()
                        }
                    }
                }
            } else {
                ScrollView {
                    LazyVStack {
                        ForEach(viewModel.messages) { message in
                            MessageView(message: message)
                        }
                    }
                }
                
                HStack {
                    TextField("Message", text: $messageText)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    
                    Button("Send") {
                        let text = messageText
                        messageText = ""
                        Task {
                            await viewModel.sendMessage(text)
                        }
                    }
                    .disabled(messageText.isEmpty)
                }
                .padding()
            }
        }
        .navigationTitle(viewModel.community.name)
        .task {
            await viewModel.fetchMessages()
        }
    }
}

// ... existing code ... 