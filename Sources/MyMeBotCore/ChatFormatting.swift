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
@available(*, deprecated, message: "Qwen-only; unused for Gemma")
public func appendNoThink(_ content: String) -> String {
    content + " /no_think"
}

// MARK: - Gemma Formatting (Pure Functions)

/// Formats a full conversation using Gemma's `<start_of_turn>` chat
/// template instead of ChatML. Gemma has no dedicated `system` role:
/// any system message is folded into the first user turn, separated
/// by a blank line. The assistant role is named `model` in Gemma.
///
/// Output shape:
/// ```
/// <start_of_turn>user
/// {system}\n\n{user}<end_of_turn>
/// <start_of_turn>model
/// {assistant}<end_of_turn>
/// ...
/// ```
public func formatGemmaConversation(
    _ messages: [ChatMessage],
    appendModelPrefix: Bool = true
) -> String {
    let folded = foldSystemIntoFirstUser(messages)
    var result = ""
    for message in folded {
        let turn = message.role == .assistant ? "model" : "user"
        result += "<start_of_turn>\(turn)\n"
            + "\(message.content)<end_of_turn>\n"
    }
    if appendModelPrefix {
        result += "<start_of_turn>model\n"
    }
    return result
}

/// Merges any leading `system` message into the first `user` message,
/// since Gemma's template has no system role. Non-leading system
/// messages (rare) are also folded into the nearest following user turn.
func foldSystemIntoFirstUser(
    _ messages: [ChatMessage]
) -> [ChatMessage] {
    var result: [ChatMessage] = []
    var pendingSystem: String?
    for message in messages {
        switch message.role {
        case .system:
            pendingSystem = [pendingSystem, message.content]
                .compactMap { $0 }
                .joined(separator: "\n\n")
        case .user:
            let content = [pendingSystem, message.content]
                .compactMap { $0 }
                .joined(separator: "\n\n")
            result.append(ChatMessage(role: .user, content: content))
            pendingSystem = nil
        case .assistant:
            result.append(message)
        }
    }
    // A trailing system message with no following user turn becomes a user turn.
    if let pendingSystem {
        result.append(ChatMessage(role: .user, content: pendingSystem))
    }
    return result
}

// MARK: - Gemma Output Cleaning (Pure Functions)

/// Gemma control/markup tokens that may leak into raw generation output.
let gemmaControlTokens = [
    "<bos>", "<eos>", "<pad>", "<end_of_turn>", "<start_of_turn>"
]

/// Truncates `text` at the earliest Gemma turn boundary, dropping any
/// hallucinated continuation. Cuts at the EARLIEST index among the first
/// `<end_of_turn>` and the first `<start_of_turn>`; returns `text`
/// unchanged when neither marker is present.
public func truncateAtGemmaTurnBoundary(_ text: String) -> String {
    let endRange = text.range(of: "<end_of_turn>")
    let startRange = text.range(of: "<start_of_turn>")
    let cut = [endRange?.lowerBound, startRange?.lowerBound]
        .compactMap { $0 }
        .min()
    guard let cut else {
        return text
    }
    return String(text[text.startIndex ..< cut])
}

/// Removes each literal Gemma control token from `text`. Does not trim.
public func stripGemmaControlTokens(_ text: String) -> String {
    var result = text
    for token in gemmaControlTokens {
        result = result.replacingOccurrences(of: token, with: "")
    }
    return result
}

/// Drops a leading `model` role label that Gemma occasionally echoes.
/// Left-trims leading whitespace/newlines, then removes a `model\n` or
/// `model\r\n` prefix. The trailing newline is REQUIRED so words like
/// "modeling" are left untouched.
public func stripLeadingModelRole(_ text: String) -> String {
    let trimmed = leftTrimWhitespace(text)
    for prefix in ["model\n", "model\r\n"] where trimmed.hasPrefix(prefix) {
        return String(trimmed.dropFirst(prefix.count))
    }
    return trimmed
}

/// Left-trims whitespace and newlines from `text`.
private func leftTrimWhitespace(_ text: String) -> String {
    let whitespace = CharacterSet.whitespacesAndNewlines
    var index = text.startIndex
    while index < text.endIndex,
          let scalar = text[index].unicodeScalars.first,
          text[index].unicodeScalars.count == 1,
          whitespace.contains(scalar) {
        index = text.index(after: index)
    }
    return String(text[index...])
}

/// Cleans raw Gemma generation output for display. Composes turn-boundary
/// truncation, control-token stripping, leading-role removal, and a final
/// whitespace trim. Idempotent: `cleanGemmaOutput(cleanGemmaOutput(x))`
/// equals `cleanGemmaOutput(x)`.
public func cleanGemmaOutput(_ text: String) -> String {
    var result = truncateAtGemmaTurnBoundary(text)
    result = stripGemmaControlTokens(result)
    result = stripLeadingModelRole(result)
    return result.trimmingCharacters(in: .whitespacesAndNewlines)
}

// MARK: - Context Windowing (Pure Functions)

/// Gemma's context window size in tokens.
public let gemmaContextWindowTokens = 16384

/// Tokens reserved as a safety margin so generation never overruns context.
public let gemmaSafetyMarginTokens = 256

/// Approximate per-turn overhead (role markers + newlines) in tokens.
public let gemmaTurnOverheadTokens = 8

/// Estimates the token count of `text`. Uses a ~3.5 bytes-per-token ratio
/// over UTF-8 length plus fixed per-turn overhead. Over-estimates by design
/// so the windowing budget stays conservative.
public func estimateTokenCount(_ text: String) -> Int {
    let bytes = Double(text.utf8.count)
    return Int(ceil(bytes / 3.5)) + gemmaTurnOverheadTokens
}

/// Selects the most-recent suffix of `messages` that fits `budgetTokens`,
/// always keeping `system` first. Drops oldest turns in WHOLE user+assistant
/// pairs so the resulting window never begins on an assistant turn. If even a
/// single turn overflows the budget, falls back to `[system, lastUserTurn]`.
public func windowConversation(
    system: ChatMessage,
    messages: [ChatMessage],
    budgetTokens: Int
) -> [ChatMessage] {
    let systemCost = estimateTokenCount(system.content)
    var kept: [ChatMessage] = []
    var used = systemCost
    for message in messages.reversed() {
        let cost = estimateTokenCount(message.content)
        if used + cost > budgetTokens {
            break
        }
        used += cost
        kept.append(message)
    }
    kept.reverse()
    kept = dropLeadingAssistantTurns(kept)
    if kept.isEmpty {
        return fallbackWindow(system: system, messages: messages)
    }
    return [system] + kept
}

/// Drops leading assistant turns so a window never starts mid-pair.
private func dropLeadingAssistantTurns(
    _ messages: [ChatMessage]
) -> [ChatMessage] {
    var result = messages
    while let first = result.first, first.role == .assistant {
        result.removeFirst()
    }
    return result
}

/// Fallback window of `[system, lastUserTurn]` when no full turn fits.
private func fallbackWindow(
    system: ChatMessage,
    messages: [ChatMessage]
) -> [ChatMessage] {
    guard let lastUser = messages.last(where: { $0.role == .user }) else {
        return [system]
    }
    return [system, lastUser]
}

/// Returns the system prompt for interactive chat. Instructs the model to
/// reply only as the assistant, with no turn markers or role labels, and to
/// use Markdown formatting where it improves readability.
public func chatSystemPrompt() -> String {
    """
    You are a friendly, concise assistant. Answer clearly and helpfully.

    When it improves readability, format your replies in Markdown: use \
    headings, **bold** and *italic* for emphasis, bulleted and numbered \
    lists, fenced code blocks for code, `inline code` for short snippets, \
    > blockquotes for quoted text, and [links](https://example.com) where \
    relevant.

    Respond ONLY as the assistant. Do not include turn markers or role \
    labels in your output.
    """
}
