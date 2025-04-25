import SwiftUI
import Combine
import Foundation
import UIKit  // Required for UIRectCorner and UIBezierPath

struct ChatMessage: Identifiable {
    let id = UUID()
    let content: String
    let isFromCurrentUser: Bool
    let timestamp: Date
    var isRead: Bool = false
}

class DirectMessageViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var newMessageText: String = ""
    @Published var isLoading: Bool = false
    @Published var error: String? = nil
    
    let otherUser: User
    
    init(otherUser: User) {
        self.otherUser = otherUser
        // In a real app, we would load conversation history from Supabase
        loadMockMessages()
    }
    
    func loadMockMessages() {
        isLoading = true
        
        // Simulate network delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self else { return }
            
            // Mock conversation data
            self.messages = [
                ChatMessage(content: "Hey, I noticed you've been listening to a lot of Taylor Swift lately!", isFromCurrentUser: false, timestamp: Date().addingTimeInterval(-86400), isRead: true),
                ChatMessage(content: "Yeah, her new album is amazing! Have you listened to it?", isFromCurrentUser: true, timestamp: Date().addingTimeInterval(-86300), isRead: true),
                ChatMessage(content: "Not yet, but I'm planning to this weekend. Any favorite tracks?", isFromCurrentUser: false, timestamp: Date().addingTimeInterval(-86200), isRead: true),
                ChatMessage(content: "Definitely check out tracks 3 and 7, they're incredible", isFromCurrentUser: true, timestamp: Date().addingTimeInterval(-3600), isRead: true),
                ChatMessage(content: "Thanks for the recommendation! I'll let you know what I think", isFromCurrentUser: false, timestamp: Date().addingTimeInterval(-3500), isRead: true)
            ]
            
            self.isLoading = false
        }
    }
    
    func sendMessage() {
        guard !newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        
        let message = ChatMessage(
            content: newMessageText,
            isFromCurrentUser: true,
            timestamp: Date()
        )
        
        messages.append(message)
        newMessageText = ""
        
        // Simulate response after a short delay
        if messages.count % 3 == 0 {
            simulateResponse()
        }
    }
    
    private func simulateResponse() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self = self else { return }
            
            let responseOptions = [
                "That's so cool! Thanks for sharing",
                "I love that song too!",
                "Have you checked out their other album?",
                "We should go to a concert sometime!",
                "What other artists do you like?"
            ]
            
            let response = ChatMessage(
                content: responseOptions.randomElement()!,
                isFromCurrentUser: false,
                timestamp: Date()
            )
            
            self.messages.append(response)
        }
    }
    
    func formatTimeAgo(_ date: Date) -> String {
        let calendar = Calendar.current
        let now = Date()
        let components = calendar.dateComponents([.minute, .hour, .day], from: date, to: now)
        
        if let day = components.day, day > 0 {
            return day == 1 ? "Yesterday" : "\(day) days ago"
        } else if let hour = components.hour, hour > 0 {
            return "\(hour)h ago"
        } else if let minute = components.minute, minute > 0 {
            return "\(minute)m ago"
        } else {
            return "Just now"
        }
    }
}

struct DirectMessageView: View {
    let otherUser: User
    @StateObject private var viewModel: DirectMessageViewModel
    @Environment(\.presentationMode) var presentationMode
    @FocusState private var isTextFieldFocused: Bool
    
    init(otherUser: User) {
        self.otherUser = otherUser
        _viewModel = StateObject(wrappedValue: DirectMessageViewModel(otherUser: otherUser))
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Navigation bar
            chatHeader
            
            // Messages
            if viewModel.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = viewModel.error {
                Text("Error: \(error)")
                    .foregroundColor(.red)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else if viewModel.messages.isEmpty {
                emptyConversationView
            } else {
                messagesView
            }
            
            // Input bar
            messageInputBar
        }
        .background(Color(hex: "F9F9F9"))
        .navigationBarHidden(true)
    }
    
    private var chatHeader: some View {
        HStack(spacing: 12) {
            Button(action: {
                presentationMode.wrappedValue.dismiss()
            }) {
                Image(systemName: "arrow.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
            }
            
            // User avatar
            if let avatarUrl = otherUser.avatarUrl, let url = URL(string: avatarUrl) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color.gray.opacity(0.3)
                }
                .frame(width: 36, height: 36)
                .clipShape(Circle())
            } else {
                Circle()
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 36, height: 36)
                    .overlay(
                        Image(systemName: "person.fill")
                            .font(.system(size: 18))
                            .foregroundColor(.gray)
                    )
            }
            
            // User info
            VStack(alignment: .leading, spacing: 2) {
                Text(otherUser.displayName ?? otherUser.username)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("Active now")
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
            }
            
            Spacer()
            
            // Audio call button
            Button(action: {
                // Audio call action
            }) {
                Image(systemName: "phone")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.primary)
                    .frame(width: 36, height: 36)
            }
            
            // Video call button
            Button(action: {
                // Video call action
            }) {
                Image(systemName: "video")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.primary)
                    .frame(width: 36, height: 36)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(Color.white)
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
    }
    
    private var emptyConversationView: some View {
        VStack(spacing: 16) {
            Spacer()
            
            if let avatarUrl = otherUser.avatarUrl, let url = URL(string: avatarUrl) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color.gray.opacity(0.3)
                }
                .frame(width: 80, height: 80)
                .clipShape(Circle())
                .padding(.bottom, 8)
            } else {
                Circle()
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 80, height: 80)
                    .overlay(
                        Image(systemName: "person.fill")
                            .font(.system(size: 32))
                            .foregroundColor(.gray)
                    )
                    .padding(.bottom, 8)
            }
            
            Text(otherUser.displayName ?? otherUser.username)
                .font(.title3)
                .fontWeight(.semibold)
            
            Text("@\(otherUser.username)")
                .font(.subheadline)
                .foregroundColor(.gray)
            
            Text("Send a message to start a conversation")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .padding(.top, 16)
            
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: "F9F9F9"))
    }
    
    private var messagesView: some View {
        ScrollViewReader { scrollProxy in
            ScrollView {
                LazyVStack(spacing: 16) {
                    ForEach(viewModel.messages) { message in
                        MessageBubble(message: message, timeAgo: viewModel.formatTimeAgo(message.timestamp))
                            .id(message.id)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .onChange(of: viewModel.messages.count) { _ in
                if let lastMessage = viewModel.messages.last {
                    withAnimation {
                        scrollProxy.scrollTo(lastMessage.id, anchor: .bottom)
                    }
                }
            }
            .onAppear {
                if let lastMessage = viewModel.messages.last {
                    scrollProxy.scrollTo(lastMessage.id, anchor: .bottom)
                }
            }
        }
    }
    
    private var messageInputBar: some View {
        HStack(spacing: 12) {
            // Camera button
            Button(action: {
                // Camera action
            }) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 20))
                    .foregroundColor(Color(hex: "4F42E9"))
                    .frame(width: 38, height: 38)
            }
            
            // Text input
            HStack {
                TextField("Message...", text: $viewModel.newMessageText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .focused($isTextFieldFocused)
                
                if !viewModel.newMessageText.isEmpty {
                    Button(action: {
                        viewModel.newMessageText = ""
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.gray)
                            .font(.system(size: 16))
                    }
                    .padding(.trailing, 8)
                }
            }
            .background(Color.white)
            .cornerRadius(20)
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color.gray.opacity(0.2), lineWidth: 1)
            )
            
            // Send button
            Button(action: {
                viewModel.sendMessage()
            }) {
                Image(systemName: viewModel.newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "mic.fill" : "arrow.up.circle.fill")
                    .font(.system(size: 24))
                    .foregroundColor(Color(hex: "4F42E9"))
                    .frame(width: 38, height: 38)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(Color.white)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: -2)
    }
}

struct MessageBubble: View {
    let message: ChatMessage
    let timeAgo: String
    
    var body: some View {
        HStack(alignment: .bottom) {
            if message.isFromCurrentUser {
                Spacer()
                
                // Message content + timestamp for current user (right aligned)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(message.content)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(LinearGradient(
                            gradient: Gradient(colors: [Color(hex: "6F5FF6"), Color(hex: "4F42E9")]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .foregroundColor(.white)
                        .cornerRadius(16, corners: [.topLeft, .topRight, .bottomLeft])
                        .cornerRadius(4, corners: [.bottomRight])
                    
                    HStack(spacing: 4) {
                        Text(timeAgo)
                            .font(.system(size: 11))
                            .foregroundColor(.gray)
                        
                        // Read indicator
                        if message.isRead {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 10))
                                .foregroundColor(Color(hex: "4F42E9"))
                        }
                    }
                }
            } else {
                // Message content + timestamp for other user (left aligned)
                VStack(alignment: .leading, spacing: 2) {
                    Text(message.content)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.white)
                        .foregroundColor(.primary)
                        .cornerRadius(16, corners: [.topLeft, .topRight, .bottomRight])
                        .cornerRadius(4, corners: [.bottomLeft])
                        .shadow(color: Color.black.opacity(0.05), radius: 1, x: 0, y: 1)
                    
                    Text(timeAgo)
                        .font(.system(size: 11))
                        .foregroundColor(.gray)
                }
                
                Spacer()
            }
        }
    }
}

#Preview {
    DirectMessageView(otherUser: User(
        id: "1",
        username: "taylor_swift",
        displayName: "Taylor Swift",
        avatarUrl: nil,
        bio: "Singer-songwriter",
        primaryMusicPlatformID: nil,
        createdAt: Date()
    ))
} 