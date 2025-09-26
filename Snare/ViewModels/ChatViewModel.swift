import Foundation
import SwiftUI

@MainActor
class ChatViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var isLoading = false
    @Published var currentInput = ""
    @Published var error: String?
    
    private let aiService = AIService.shared
    private let onboardingTools = OnboardingTools.shared
    private let onboardingState = OnboardingState.shared
    
    init() {
        setupInitialMessage()
    }
    
    func setupInitialMessage() {
        // Add system message for current onboarding step
        let systemMessage = ChatMessage(
            role: .system,
            content: onboardingState.currentStep.systemPrompt
        )
        
        messages = [systemMessage]
        
        // Add welcome message from assistant
        if onboardingState.currentStep == .welcome {
            addAssistantMessage("Hey there! 👋 Welcome to Snare! I'm here to help you get set up and discover amazing music. \n\nSnare is all about sharing your music taste with friends and discovering new songs based on what people you trust are listening to. \n\nI'll walk you through setting up your profile, connecting your music account, and writing your first review. Ready to dive in? 🎵")
        }
    }
    
    func sendMessage() {
        guard !currentInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        
        let userMessage = ChatMessage(role: .user, content: currentInput)
        messages.append(userMessage)
        
        let input = currentInput
        currentInput = ""
        
        Task {
            await processMessage(input)
        }
    }
    
    private func processMessage(_ input: String) async {
        isLoading = true
        error = nil
        
        do {
            // Get recent messages for context (last 10 messages)
            let recentMessages = Array(messages.suffix(10))
            
            let response = try await aiService.sendMessage(
                messages: recentMessages,
                tools: OnboardingTools.availableTools
            )
            
            // Add assistant response
            messages.append(response.message)
            
            // Process any tool calls
            if let toolCalls = response.toolCalls {
                await processToolCalls(toolCalls)
            }
            
        } catch {
            self.error = error.localizedDescription
            print("[ChatViewModel] Error: \(error)")
        }
        
        isLoading = false
    }
    
    private func processToolCalls(_ toolCalls: [ChatToolCall]) async {
        for toolCall in toolCalls {
            do {
                // Parse arguments
                let argumentsData = toolCall.function.arguments.data(using: .utf8) ?? Data()
                let arguments = try JSONSerialization.jsonObject(with: argumentsData) as? [String: Any] ?? [:]
                
                // Execute tool
                let result = try await onboardingTools.executeTool(
                    name: toolCall.function.name,
                    arguments: arguments
                )
                
                // Add tool result message
                let toolResultMessage = ChatMessage(
                    role: .tool,
                    content: result,
                    toolCallId: toolCall.id
                )
                messages.append(toolResultMessage)
                
                // Handle step progression
                await handleStepProgression(toolName: toolCall.function.name)
                
                // Handle special cases
                await handleSpecialActions(toolName: toolCall.function.name)
                
            } catch {
                let errorMessage = ChatMessage(
                    role: .tool,
                    content: "❌ Error: \(error.localizedDescription)",
                    toolCallId: toolCall.id
                )
                messages.append(errorMessage)
            }
        }
    }
    
    private func handleStepProgression(toolName: String) async {
        let currentStep = onboardingState.currentStep
        
        switch toolName {
        case "updateDisplayName", "updateBio", "updateWebsiteLink":
            if currentStep == .profileSetup {
                // Check if we should advance to next step
                await checkProfileSetupCompletion()
            }
        case "connectMusicAccount":
            if currentStep == .musicConnection {
                onboardingState.markStepCompleted(.musicConnection)
                onboardingState.advanceToStep(.firstReview)
                await updateSystemPrompt()
            }
        case "createFirstReview":
            if currentStep == .firstReview {
                onboardingState.markStepCompleted(.firstReview)
                onboardingState.advanceToStep(.musicTaste)
                await updateSystemPrompt()
            }
        case "setMusicTaste":
            if currentStep == .musicTaste {
                onboardingState.markStepCompleted(.musicTaste)
                onboardingState.advanceToStep(.complete)
                await updateSystemPrompt()
            }
        case "completeOnboarding":
            onboardingState.completeOnboarding()
        default:
            break
        }
    }
    
    private func checkProfileSetupCompletion() async {
        // For now, just advance after any profile update
        // In a more sophisticated flow, we could require multiple fields
        onboardingState.markStepCompleted(.profileSetup)
        onboardingState.advanceToStep(.musicConnection)
        await updateSystemPrompt()
        
        // Add a message encouraging them to continue
        addAssistantMessage("Great! Your profile is looking good. Now let's connect your music account so we can sync your listening history and give you personalized recommendations! 🎵")
    }
    
    private func updateSystemPrompt() async {
        // Update the system message for the new step
        let newSystemMessage = ChatMessage(
            role: .system,
            content: onboardingState.currentStep.systemPrompt
        )
        
        // Replace the first system message
        if let index = messages.firstIndex(where: { $0.role == .system }) {
            messages[index] = newSystemMessage
        } else {
            messages.insert(newSystemMessage, at: 0)
        }
    }
    
    private func handleSpecialActions(toolName: String) async {
        switch toolName {
        case "completeOnboarding":
            // Add a delay before dismissing to let the user read the completion message
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                NotificationCenter.default.post(name: .onboardingCompleted, object: nil)
            }
        default:
            break
        }
    }
    
    private func addAssistantMessage(_ content: String) {
        let message = ChatMessage(role: .assistant, content: content)
        messages.append(message)
    }
    
    // MARK: - Public Methods
    
    func resetChat() {
        messages.removeAll()
        currentInput = ""
        error = nil
        setupInitialMessage()
    }
    
    func skipOnboarding() {
        onboardingState.completeOnboarding()
        NotificationCenter.default.post(name: .onboardingCompleted, object: nil)
    }
    
    // For post-onboarding chat
    func startRegularChat() {
        messages.removeAll()
        
        let systemMessage = ChatMessage(
            role: .system,
            content: """
            You are a helpful music discovery assistant for Snare, a social music app.
            
            Your personality: Friendly, knowledgeable about music, casual but helpful. You love discovering new music and helping users explore their taste.
            
            You can help users with:
            - Music recommendations
            - Finding new artists or songs
            - Understanding their music taste
            - App features and navigation
            - General music discussion
            
            Keep responses concise but engaging. Use emojis occasionally. Be conversational and enthusiastic about music.
            """
        )
        
        messages = [systemMessage]
        
        addAssistantMessage("Hey! 👋 I'm your music discovery assistant. I can help you find new songs, explore artists, or just chat about music. What are you in the mood for today? 🎵")
    }
}