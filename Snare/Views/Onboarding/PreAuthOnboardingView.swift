import SwiftUI

struct PreAuthOnboardingView: View {
    @StateObject private var viewModel = PreAuthChatViewModel()
    @StateObject private var onboardingState = PreAuthOnboardingState.shared
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    
    // Post-auth modal states
    @State private var showProfileModal = false
    @State private var showMusicProviderModal = false
    @State private var isPostAuthFlow = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Messages
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(viewModel.messages.filter { $0.role != .system }) { message in
                                ChatMessageView(message: message)
                                    .id(message.id)
                            }
                            
                            if viewModel.isLoading {
                                ChatLoadingView()
                            }
                            
                            // Quick replies if available
                            if let quickReplies = viewModel.getQuickReplies(), !quickReplies.isEmpty {
                                QuickRepliesView(replies: quickReplies) { reply in
                                    viewModel.currentInput = reply
                                    viewModel.sendMessage()
                                }
                                .padding(.horizontal, 16)
                            }
                            
                            // Sign-in options when ready
                            if viewModel.showSignInOptions {
                                signInOptionsView
                                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                    .onChange(of: viewModel.messages.count) { _ in
                        if let lastMessage = viewModel.messages.last {
                            withAnimation(.easeOut(duration: 0.3)) {
                                proxy.scrollTo(lastMessage.id, anchor: .bottom)
                            }
                        }
                    }
                    .onChange(of: viewModel.showSignInOptions) { _ in
                        withAnimation(.easeOut(duration: 0.5)) {
                            proxy.scrollTo("signin-options", anchor: .bottom)
                        }
                    }
                }
                
                // Input area (hide when sign-in options are shown or in post-auth modal flow)
                if !viewModel.showSignInOptions && !showProfileModal && !showMusicProviderModal {
                    chatInput
                }
            }
            .background(AppColors.background)
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(isPresented: $showProfileModal) {
            PostAuthOnboardingModalView(onComplete: {
                // After profile setup, show AI message and then music provider modal
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    viewModel.addPostAuthMessage("Great! Your profile looks fantastic. Now let's set up your music provider so I can give you personalized recommendations.")
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        showMusicProviderModal = true
                    }
                }
            })
            .environmentObject(authViewModel)
        }
        .sheet(isPresented: $showMusicProviderModal) {
            PostAuthMusicProviderModalView(onComplete: {
                // After music provider setup, finish the onboarding with AI message
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    viewModel.addPostAuthMessage("Perfect! 🎵 You're all set up. Welcome to Snare! Feel free to ask me anything about music, or start exploring your personalized recommendations.")
                    
                    // Mark onboarding as complete
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                        NotificationCenter.default.post(name: .preAuthOnboardingCompleted, object: nil)
                    }
                }
            })
            .environmentObject(MusicPlatformAuthViewModel.shared)
            .environmentObject(authViewModel)
        }
    }
    
    
    private var chatInput: some View {
        VStack(spacing: 0) {
            Divider()
                .background(Color.secondary.opacity(0.2))
            
            HStack(spacing: 12) {
                TextField("Share your music taste...", text: $viewModel.currentInput, axis: .vertical)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    .background(
                        RoundedRectangle(cornerRadius: 25)
                            .fill(Color(.systemGray6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 25)
                                    .stroke(Color.blue.opacity(0.3), lineWidth: 1)
                            )
                    )
                    .lineLimit(1...4)
                    .font(.system(size: 16))
                
                Button(action: viewModel.sendMessage) {
                    ZStack {
                        Circle()
                            .fill(viewModel.currentInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray.opacity(0.3) : Color.blue)
                            .frame(width: 44, height: 44)
                        
                        Image(systemName: "arrow.up")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
                .disabled(viewModel.currentInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isLoading)
                .animation(.easeInOut(duration: 0.2), value: viewModel.currentInput.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(AppColors.background)
    }
    
    private var signInOptionsView: some View {
        VStack(spacing: 20) {
            Divider()
                .padding(.horizontal, 16)
            
            VStack(spacing: 16) {
                // Sign in with Apple
                Button(action: {
                    Task {
                        await signInWithApple()
                    }
                }) {
                    HStack(spacing: 12) {
                        Image(systemName: "applelogo")
                            .font(.system(size: 18, weight: .medium))
                        
                        Text("Continue with Apple")
                            .font(.system(size: 16, weight: .medium))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.black)
                    .cornerRadius(12)
                }
                .disabled(authViewModel.isLoading)
                
                // Sign in with Google
                Button(action: {
                    Task {
                        await signInWithGoogle()
                    }
                }) {
                    HStack(spacing: 12) {
                        Image(systemName: "globe")
                            .font(.system(size: 18, weight: .medium))
                        
                        Text("Continue with Google")
                            .font(.system(size: 16, weight: .medium))
                    }
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                }
                .disabled(authViewModel.isLoading)
                
                if authViewModel.isLoading {
                    HStack {
                        ProgressView()
                            .scaleEffect(0.8)
                        Text("Signing in...")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 8)
                }
                
                // Skip for now option
                Button("Maybe later") {
                    viewModel.completeOnboarding()
                    NotificationCenter.default.post(name: .preAuthOnboardingCompleted, object: nil)
                }
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .padding(.top, 8)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .id("signin-options")
    }
    
    private func signInWithApple() async {
        // Store collected data before auth
        let collectedData = onboardingState.getCollectedProfileData()
        print("[PreAuthOnboarding] Collected data: \(collectedData)")
        
        await authViewModel.signInWithApple()
        
        if authViewModel.isAuthenticated {
            // Apply collected data to profile after successful auth
            await applyCollectedDataToProfile(collectedData)
            
            // Continue in the same chat with post-auth flow
            await MainActor.run {
                isPostAuthFlow = true
                // Add welcome message and trigger profile modal
                viewModel.addPostAuthMessage("Awesome! Welcome to Snare! 🎉 Now let's set up your profile so other music lovers can find you.")
                
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    showProfileModal = true
                }
            }
        }
    }
    
    private func signInWithGoogle() async {
        // Store collected data before auth
        let collectedData = onboardingState.getCollectedProfileData()
        print("[PreAuthOnboarding] Collected data: \(collectedData)")
        
        await authViewModel.signInWithGoogle()
        
        if authViewModel.isAuthenticated {
            // Apply collected data to profile after successful auth
            await applyCollectedDataToProfile(collectedData)
            
            // Continue in the same chat with post-auth flow
            await MainActor.run {
                isPostAuthFlow = true
                // Add welcome message and trigger profile modal
                viewModel.addPostAuthMessage("Awesome! Welcome to Snare! 🎉 Now let's set up your profile so other music lovers can find you.")
                
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    showProfileModal = true
                }
            }
        }
    }
    
    private func applyCollectedDataToProfile(_ data: [String: Any]) async {
        do {
            // Use the OnboardingDataService to apply collected data to the user's profile
            try await OnboardingDataService.shared.applyPreAuthDataToProfile(data)
            print("[PreAuthOnboarding] Successfully applied collected data to user profile")
        } catch {
            print("[PreAuthOnboarding] Failed to apply collected data: \(error)")
            // Store data for retry later
            OnboardingDataService.shared.storePreAuthData(data)
        }
    }
}

struct QuickRepliesView: View {
    let replies: [String]
    let onReplySelected: (String) -> Void
    
    var body: some View {
        LazyVGrid(columns: [
            GridItem(.adaptive(minimum: 120), spacing: 8)
        ], spacing: 8) {
            ForEach(replies, id: \.self) { reply in
                Button(action: {
                    onReplySelected(reply)
                }) {
                    Text(reply)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(.systemGray6))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16)
                                        .stroke(Color.blue.opacity(0.3), lineWidth: 1)
                                )
                        )
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(.vertical, 8)
    }
}

#Preview {
    PreAuthOnboardingView()
        .environmentObject(AuthViewModel())
}
