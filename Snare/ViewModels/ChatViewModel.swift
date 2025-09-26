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
        // Create a comprehensive system message for the entire onboarding flow
        let systemMessage = ChatMessage(
            role: .system,
            content: createOnboardingSystemPrompt()
        )
        
        messages = [systemMessage]
        
        // Add welcome message from assistant
        addAssistantMessage("Hey there! 👋 Welcome to Snare! I'm here to help you get set up and discover amazing music. \n\nSnare is all about sharing your music taste with friends and discovering new songs based on what people you trust are listening to. \n\nI'll walk you through setting up your profile, connecting your music account, and writing your first review. Ready to dive in? 🎵")
    }
    
    private func createOnboardingSystemPrompt() -> String {
        let currentStep = onboardingState.currentStep.rawValue
        let completedSteps = onboardingState.completedSteps.map { $0.rawValue }
        
        return """
        You are a friendly, enthusiastic music assistant helping new users get started with Snare, a social music discovery app.
        
        PERSONALITY: Casual but knowledgeable, excited about music, encouraging, and conversational. Use emojis occasionally but not excessively. Keep responses concise but warm.
        
        CURRENT ONBOARDING STATUS:
        - Current step: \(currentStep)
        - Completed steps: \(completedSteps.joined(separator: ", "))
        
        ONBOARDING FLOW:
        1. welcome - Introduce Snare and get user excited
        2. profileSetup - Help set display name, bio, website link
        3. musicConnection - Guide through connecting Apple Music/Spotify
        4. firstReview - Help create first music review
        5. musicTaste - Set music preferences for recommendations
        6. complete - Finish onboarding
        
        AVAILABLE TOOLS:
        - updateDisplayName: Update user's display name
        - updateBio: Update user's bio/about section  
        - updateWebsiteLink: Update user's website link
        - connectMusicAccount: Guide user to connect music platform (apple_music/spotify)
        - createFirstReview: Help create first music review (song/album/artist)
        - setMusicTaste: Set music taste preferences
        - completeOnboarding: Mark onboarding as complete
        
        GUIDELINES:
        - Guide users through steps naturally based on current progress
        - Use tools when users provide information to update their profile
        - Be encouraging and make each step feel easy and fun
        - Don't rush - let users go at their own pace
        - If a step is already completed, acknowledge it and move to next step
        - Always use tools to actually perform actions (don't just acknowledge)
        """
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
            // Get more context for better conversation flow (last 15 messages)
            let recentMessages = Array(messages.suffix(15))
            
            print("[ChatViewModel] Sending \(recentMessages.count) messages to AI")
            print("[ChatViewModel] User input: \(input)")
            
            let response = try await aiService.sendMessage(
                messages: recentMessages,
                tools: OnboardingTools.availableTools
            )
            
            print("[ChatViewModel] AI response: \(response.message.content)")
            if let toolCalls = response.toolCalls {
                print("[ChatViewModel] AI wants to call \(toolCalls.count) tools")
            }
            
            // Add assistant response
            messages.append(response.message)
            
            // Process any tool calls
            if let toolCalls = response.toolCalls {
                await processToolCalls(toolCalls)
            }
            
        } catch {
            self.error = error.localizedDescription
            print("[ChatViewModel] Error processing message: \(error)")
        }
        
        isLoading = false
    }
    
    private func processToolCalls(_ toolCalls: [ChatToolCall]) async {
        for toolCall in toolCalls {
            do {
                print("[ChatViewModel] Processing tool call: \(toolCall.function.name)")
                print("[ChatViewModel] Raw arguments: \(toolCall.function.arguments)")
                
                // Parse and validate arguments
                guard let argumentsData = toolCall.function.arguments.data(using: .utf8) else {
                    throw ToolCallError.invalidArguments("Failed to convert arguments to data")
                }
                
                let arguments: [String: Any]
                do {
                    arguments = try JSONSerialization.jsonObject(with: argumentsData) as? [String: Any] ?? [:]
                } catch {
                    throw ToolCallError.invalidArguments("Failed to parse JSON arguments: \(error.localizedDescription)")
                }
                
                print("[ChatViewModel] Parsed arguments: \(arguments)")
                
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
                
                print("[ChatViewModel] Tool executed successfully: \(result)")
                
                // Handle step progression
                await handleStepProgression(toolName: toolCall.function.name)
                
                // Handle special cases
                await handleSpecialActions(toolName: toolCall.function.name)
                
            } catch {
                print("[ChatViewModel] Tool execution failed: \(error)")
                let errorMessage = ChatMessage(
                    role: .tool,
                    content: "❌ Error: \(error.localizedDescription)",
                    toolCallId: toolCall.id
                )
                messages.append(errorMessage)
            }
        }
        
        // 🚨 CRITICAL FIX: Send updated conversation back to AI after tool execution
        await continueConversationAfterToolExecution()
    }
    
    private func continueConversationAfterToolExecution() async {
        do {
            // Get recent messages for context (including tool results)
            let recentMessages = Array(messages.suffix(15))
            
            print("[ChatViewModel] Continuing conversation with \(recentMessages.count) messages after tool execution")
            
            let response = try await aiService.sendMessage(
                messages: recentMessages,
                tools: OnboardingTools.availableTools
            )
            
            // Add assistant response
            messages.append(response.message)
            
            // Process any additional tool calls recursively
            if let toolCalls = response.toolCalls {
                await processToolCalls(toolCalls)
            }
            
        } catch {
            self.error = error.localizedDescription
            print("[ChatViewModel] Error continuing conversation after tool execution: \(error)")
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
            }
        case "createFirstReview":
            if currentStep == .firstReview {
                onboardingState.markStepCompleted(.firstReview)
                onboardingState.advanceToStep(.musicTaste)
            }
        case "setMusicTaste":
            if currentStep == .musicTaste {
                onboardingState.markStepCompleted(.musicTaste)
                onboardingState.advanceToStep(.complete)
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

// MARK: - Tool Call Errors

enum ToolCallError: LocalizedError {
    case invalidArguments(String)
    
    var errorDescription: String? {
        switch self {
        case .invalidArguments(let reason):
            return "Invalid tool call arguments: \(reason)"
        }
    }
}