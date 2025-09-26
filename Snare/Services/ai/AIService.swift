import Foundation

@MainActor
class AIService: ObservableObject {
    static let shared = AIService()
    
    @Published var isLoading = false
    
    private let openAIAPIKey: String
    private let baseURL = "https://api.openai.com/v1/chat/completions"
    
    private init() {
        // Get API key from environment or config
        self.openAIAPIKey = AppConfig.shared.openAIAPIKey
    }
    
    // MARK: - Chat Completion
    
    func sendMessage(
        messages: [ChatMessage],
        tools: [AITool]? = nil,
        temperature: Double = 0.7
    ) async throws -> ChatResponse {
        isLoading = true
        defer { isLoading = false }
        
        guard !openAIAPIKey.isEmpty else {
            throw AIError.missingAPIKey
        }
        
        let request = ChatCompletionRequest(
            model: "gpt-4o-mini", // Using more recent, efficient model
            messages: messages.map { $0.toAPIMessage() },
            temperature: temperature,
            tools: tools?.map { $0.toAPITool() }
        )
        
        guard let url = URL(string: baseURL) else {
            throw AIError.invalidURL
        }
        
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.addValue("Bearer \(openAIAPIKey)", forHTTPHeaderField: "Authorization")
        urlRequest.addValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let jsonData = try JSONEncoder().encode(request)
        urlRequest.httpBody = jsonData
        
        // Debug logging
        print("[AIService] Sending request to OpenAI with \(request.messages.count) messages")
        if let tools = request.tools {
            print("[AIService] Available tools: \(tools.map { $0.function.name })")
        }
        
        let (data, response) = try await URLSession.shared.data(for: urlRequest)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIError.invalidResponse
        }
        
        guard httpResponse.statusCode == 200 else {
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            print("[AIService] API Error \(httpResponse.statusCode): \(errorMessage)")
            throw AIError.apiError(httpResponse.statusCode, errorMessage)
        }
        
        let completion = try JSONDecoder().decode(ChatCompletionResponse.self, from: data)
        
        guard let choice = completion.choices.first else {
            print("[AIService] No choices in API response")
            throw AIError.noResponse
        }
        
        print("[AIService] Received response with content: \(choice.message.content ?? "nil")")
        if let toolCalls = choice.message.tool_calls {
            print("[AIService] AI requested \(toolCalls.count) tool calls: \(toolCalls.map { $0.function.name })")
        }
        
        let assistantToolCalls = choice.message.tool_calls?.map { toolCall in
            ChatToolCall(
                id: toolCall.id,
                function: ChatFunction(
                    name: toolCall.function.name,
                    arguments: toolCall.function.arguments
                )
            )
        }
        
        return ChatResponse(
            message: ChatMessage(
                role: .assistant,
                content: choice.message.content ?? "",
                toolCalls: assistantToolCalls
            ),
            toolCalls: assistantToolCalls
        )
    }
}

// MARK: - Models

struct ChatMessage: Codable, Identifiable {
    let id = UUID()
    let role: Role
    let content: String
    let toolCalls: [ChatToolCall]?
    let toolCallId: String?
    
    enum Role: String, Codable {
        case system
        case user
        case assistant
        case tool
    }
    
    init(role: Role, content: String, toolCalls: [ChatToolCall]? = nil, toolCallId: String? = nil) {
        self.role = role
        self.content = content
        self.toolCalls = toolCalls
        self.toolCallId = toolCallId
    }
    
    fileprivate func toAPIMessage() -> APIMessage {
        APIMessage(
            role: role.rawValue,
            content: content,
            tool_calls: toolCalls?.map { $0.toAPIToolCall() },
            tool_call_id: toolCallId
        )
    }
}

struct ChatToolCall: Codable {
    let id: String
    let function: ChatFunction
    fileprivate func toAPIToolCall() -> APIToolCall {
        APIToolCall(
            id: id,
            type: "function",
            function: APIFunction(
                name: function.name,
                arguments: function.arguments
            )
        )
    }
}

struct ChatFunction: Codable {
    let name: String
    let arguments: String
}

struct ChatResponse {
    let message: ChatMessage
    let toolCalls: [ChatToolCall]?
}

// MARK: - API Models

private struct ChatCompletionRequest: Codable {
    let model: String
    let messages: [APIMessage]
    let temperature: Double
    let tools: [APITool]?
}

private struct APIMessage: Codable {
    let role: String
    let content: String
    let tool_calls: [APIToolCall]?
    let tool_call_id: String?
}

private struct APIToolCall: Codable {
    let id: String
    let type: String
    let function: APIFunction
}

private struct APIFunction: Codable {
    let name: String
    let arguments: String
}

private struct ChatCompletionResponse: Codable {
    let choices: [Choice]
    
    struct Choice: Codable {
        let message: Message
        
        struct Message: Codable {
            let content: String?
            let tool_calls: [ToolCall]?
            
            struct ToolCall: Codable {
                let id: String
                let function: Function
                
                struct Function: Codable {
                    let name: String
                    let arguments: String
                }
            }
        }
    }
}

// MARK: - Errors

enum AIError: LocalizedError {
    case missingAPIKey
    case invalidURL
    case invalidResponse
    case noResponse
    case apiError(Int, String)
    
    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "OpenAI API key is missing"
        case .invalidURL:
            return "Invalid API URL"
        case .invalidResponse:
            return "Invalid response from API"
        case .noResponse:
            return "No response from API"
        case .apiError(let code, let message):
            return "API Error \(code): \(message)"
        }
    }
}

// MARK: - AI Tools

struct AITool: Codable {
    let type: String = "function"
    let function: AIFunction
    
    fileprivate func toAPITool() -> APITool {
        APITool(type: type, function: function)
    }
}

private struct APITool: Codable {
    let type: String
    let function: AIFunction
}

struct AIFunction: Codable {
    let name: String
    let description: String
    let parameters: AIParameters
}

struct AIParameters: Codable {
    let type: String = "object"
    let properties: [String: AIProperty]
    let required: [String]
}

struct AIProperty: Codable {
    let type: String
    let description: String
    let enumValues: [String]?

    enum CodingKeys: String, CodingKey {
        case type
        case description
        case enumValues = "enum"
    }

    init(type: String, description: String, enumValues: [String]? = nil) {
        self.type = type
        self.description = description
        self.enumValues = enumValues
    }
}
