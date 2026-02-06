import Foundation

// MARK: - Chat Types

/// A role in a ChatML conversation.
public enum ChatRole: String, Equatable, Sendable {
    case system
    case user
    case assistant
}

/// A single message in a chat conversation.
public struct ChatMessage: Equatable, Sendable {
    public let role: ChatRole
    public let content: String

    public init(role: ChatRole, content: String) {
        self.role = role
        self.content = content
    }
}

// MARK: - ChatML Formatting (Pure Functions)

/// Formats a single ChatML message.
/// Output: `<|im_start|>role\ncontent<|im_end|>\n`
public func formatChatMLMessage(
    _ message: ChatMessage
) -> String {
    "<|im_start|>\(message.role.rawValue)\n"
        + "\(message.content)<|im_end|>\n"
}

/// Formats a full ChatML conversation from a list of messages.
/// When `appendAssistantPrefix` is true, appends
/// `<|im_start|>assistant\n` to prompt the model to respond.
public func formatChatMLConversation(
    _ messages: [ChatMessage],
    appendAssistantPrefix: Bool = true
) -> String {
    var result = ""
    for message in messages {
        result += formatChatMLMessage(message)
    }
    if appendAssistantPrefix {
        result += "<|im_start|>assistant\n"
    }
    return result
}

/// Returns the default system prompt for general chat.
public func defaultSystemPrompt() -> String {
    "You are a helpful assistant."
}

/// Appends `/no_think` to a user message to disable Qwen3's
/// chain-of-thought reasoning for faster responses.
public func appendNoThink(_ content: String) -> String {
    content + " /no_think"
}
