import Foundation

/// AI companies the Coach can use with the user's own API key (Settings → AI Coach).
/// Everything except Claude speaks the OpenAI-compatible Chat Completions format.
enum AIProvider: String, CaseIterable, Identifiable, Codable, Hashable {
    case deepseek, openai, gemini, claude, qwen, openrouter, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .deepseek: return "DeepSeek"
        case .openai: return "OpenAI (ChatGPT)"
        case .gemini: return "Google Gemini"
        case .claude: return "Anthropic Claude"
        case .qwen: return "Alibaba Qwen"
        case .openrouter: return "OpenRouter"
        case .custom: return "Custom (OpenAI-compatible)"
        }
    }

    /// Short name for the Coach header.
    var shortName: String {
        switch self {
        case .deepseek: return "DeepSeek"
        case .openai: return "OpenAI"
        case .gemini: return "Gemini"
        case .claude: return "Claude"
        case .qwen: return "Qwen"
        case .openrouter: return "OpenRouter"
        case .custom: return "your AI provider"
        }
    }

    /// Sensible default model; users can override it in Settings.
    var defaultModel: String {
        switch self {
        case .deepseek: return "deepseek-flash"
        case .openai: return "gpt-6-luna"
        case .gemini: return "gemini-3.8-flash"
        case .claude: return "claude-haiku-5-5"
        case .qwen: return "qwen-plus"
        case .openrouter: return "openrouter/auto"
        case .custom: return ""
        }
    }

    /// OpenAI-compatible base URL (".../chat/completions" is appended). Nil for Claude and Custom.
    var baseURL: String? {
        switch self {
        case .deepseek: return "https://api.deepseek.com"
        case .openai: return "https://api.openai.com/v1"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta/openai"
        case .qwen: return "https://dashscope-intl.aliyuncs.com/compatible-mode/v1"
        case .openrouter: return "https://openrouter.ai/api/v1"
        case .claude, .custom: return nil
        }
    }

    /// Where users create a key.
    var keyPage: URL? {
        switch self {
        case .deepseek: return URL(string: "https://platform.deepseek.com/api_keys")
        case .openai: return URL(string: "https://platform.openai.com/api-keys")
        case .gemini: return URL(string: "https://aistudio.google.com/app/apikey")
        case .claude: return URL(string: "https://console.anthropic.com/settings/keys")
        case .qwen: return URL(string: "https://modelstudio.console.alibabacloud.com/")
        case .openrouter: return URL(string: "https://openrouter.ai/keys")
        case .custom: return nil
        }
    }

    var keyPlaceholder: String {
        switch self {
        case .deepseek, .openai, .qwen: return "sk-…"
        case .gemini: return "AIza…"
        case .claude: return "sk-ant-…"
        case .openrouter: return "sk-or-…"
        case .custom: return "API key"
        }
    }
}

/// Talks to the chosen provider. Keys come only from the user (stored on-device in Settings).
enum CloudAI {

    enum CloudError: LocalizedError {
        case http(Int, String)
        case empty
        case badURL
        case noModel
        var errorDescription: String? {
            switch self {
            case .http(let code, let msg):
                if code == 401 || code == 403 { return "The API key was rejected. Check it in Settings → AI Coach." }
                if code == 402 { return "The account has no balance left. Top it up on the provider's website." }
                if code == 404 { return "Model or address not found. Check the model name in Settings → AI Coach. \(msg)" }
                if code == 429 { return "The AI service is busy or out of quota. Try again in a moment." }
                return "The AI service returned an error (\(code)). \(msg)"
            case .empty: return "The AI service sent an empty reply."
            case .badURL: return "The custom base URL isn't valid."
            case .noModel: return "Enter a model name in Settings → AI Coach."
            }
        }
    }

    struct Turn {
        enum Role: String { case user, assistant }
        var role: Role
        var text: String
    }

    /// One call to the provider with the whole conversation.
    static func respond(provider: AIProvider, apiKey: String, model: String, customBaseURL: String,
                        history: [Turn], system: String) async throws -> String {
        let turns = normalized(history)
        let modelName = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !modelName.isEmpty else { throw CloudError.noModel }

        if provider == .claude {
            return try await respondAnthropic(turns: turns, system: system, apiKey: apiKey, model: modelName)
        }
        let base = (provider == .custom ? customBaseURL : (provider.baseURL ?? ""))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBase = base.hasSuffix("/") ? String(base.dropLast()) : base
        guard let url = URL(string: trimmedBase + "/chat/completions"), url.scheme?.hasPrefix("http") == true else {
            throw CloudError.badURL
        }
        return try await respondOpenAICompatible(url: url, turns: turns, system: system, apiKey: apiKey, model: modelName)
    }

    /// Alternating turns that start with the user, last 16 only.
    private static func normalized(_ history: [Turn]) -> [Turn] {
        var merged: [Turn] = []
        for turn in history where !turn.text.isEmpty {
            if merged.isEmpty && turn.role == .assistant { continue }
            if let last = merged.last, last.role == turn.role {
                merged[merged.count - 1].text += "\n\n" + turn.text
            } else {
                merged.append(turn)
            }
        }
        if merged.count > 16 { merged = Array(merged.suffix(16)) }
        while let first = merged.first, first.role != .user { merged.removeFirst() }
        return merged
    }

    private struct ErrorBody: Decodable {
        struct Detail: Decodable { let message: String? }
        let error: Detail?
    }

    private static func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            let message = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error?.message
                ?? String(data: data.prefix(200), encoding: .utf8) ?? ""
            throw CloudError.http(code, message)
        }
        return data
    }

    // MARK: OpenAI-compatible (DeepSeek, OpenAI, Gemini, Qwen, OpenRouter, custom)

    private struct ChatRequest: Encodable {
        struct Message: Encodable { let role: String; let content: String }
        let model: String
        let messages: [Message]
        let stream: Bool
    }

    private struct ChatResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String? }
            let message: Message
        }
        let choices: [Choice]
    }

    private static func respondOpenAICompatible(url: URL, turns: [Turn], system: String,
                                                apiKey: String, model: String) async throws -> String {
        var messages = [ChatRequest.Message(role: "system", content: system)]
        messages += turns.map { ChatRequest.Message(role: $0.role.rawValue, content: $0.text) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("Ember Fitness", forHTTPHeaderField: "X-Title")
        request.httpBody = try JSONEncoder().encode(ChatRequest(model: model, messages: messages, stream: false))

        let data = try await send(request)
        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        let text = (decoded.choices.first?.message.content ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw CloudError.empty }
        return text
    }

    // MARK: Anthropic Claude (Messages API)

    private struct ClaudeRequest: Encodable {
        struct Message: Encodable { let role: String; let content: String }
        let model: String
        let max_tokens: Int
        let system: String
        let messages: [Message]
    }

    private struct ClaudeResponse: Decodable {
        struct Block: Decodable { let type: String; let text: String? }
        let content: [Block]
    }

    private static func respondAnthropic(turns: [Turn], system: String, apiKey: String, model: String) async throws -> String {
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.httpBody = try JSONEncoder().encode(ClaudeRequest(
            model: model, max_tokens: 800, system: system,
            messages: turns.map { .init(role: $0.role.rawValue, content: $0.text) }))

        let data = try await send(request)
        let decoded = try JSONDecoder().decode(ClaudeResponse.self, from: data)
        let text = decoded.content.compactMap { $0.text }.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw CloudError.empty }
        return text
    }
}
