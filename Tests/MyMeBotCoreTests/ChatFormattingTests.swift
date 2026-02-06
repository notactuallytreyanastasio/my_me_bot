import Foundation
@testable import MyMeBotCore
import Testing

@Suite("ChatML Message Formatting Tests")
struct ChatMLMessageTests {
    @Test("System message formats correctly")
    func systemMessage() {
        let message = ChatMessage(
            role: .system,
            content: "You are a helpful assistant."
        )
        let result = formatChatMLMessage(message)
        #expect(
            result
                == "<|im_start|>system\nYou are a helpful assistant.<|im_end|>\n"
        )
    }

    @Test("User message formats correctly")
    func userMessage() {
        let message = ChatMessage(
            role: .user,
            content: "Hello!"
        )
        let result = formatChatMLMessage(message)
        #expect(
            result == "<|im_start|>user\nHello!<|im_end|>\n"
        )
    }

    @Test("Assistant message formats correctly")
    func assistantMessage() {
        let message = ChatMessage(
            role: .assistant,
            content: "Hi there!"
        )
        let result = formatChatMLMessage(message)
        #expect(
            result
                == "<|im_start|>assistant\nHi there!<|im_end|>\n"
        )
    }

    @Test("Empty content formats correctly")
    func emptyContent() {
        let message = ChatMessage(role: .user, content: "")
        let result = formatChatMLMessage(message)
        #expect(
            result == "<|im_start|>user\n<|im_end|>\n"
        )
    }
}

@Suite("ChatML Conversation Formatting Tests")
struct ChatMLConversationTests {
    @Test("Single user message with assistant prefix")
    func singleMessageWithPrefix() {
        let messages = [
            ChatMessage(role: .user, content: "Hello!")
        ]
        let result = formatChatMLConversation(messages)
        #expect(result.contains("<|im_start|>user\nHello!<|im_end|>"))
        #expect(result.hasSuffix("<|im_start|>assistant\n"))
    }

    @Test("Full conversation with system prompt")
    func fullConversation() {
        let messages = [
            ChatMessage(
                role: .system, content: "You are helpful."
            ),
            ChatMessage(role: .user, content: "Hi"),
            ChatMessage(role: .assistant, content: "Hello!"),
            ChatMessage(role: .user, content: "How are you?")
        ]
        let result = formatChatMLConversation(messages)
        #expect(
            result.hasPrefix("<|im_start|>system\n")
        )
        #expect(result.hasSuffix("<|im_start|>assistant\n"))
        #expect(result.contains("Hello!<|im_end|>"))
        #expect(result.contains("How are you?<|im_end|>"))
    }

    @Test("Without assistant prefix")
    func withoutPrefix() {
        let messages = [
            ChatMessage(role: .user, content: "Hi")
        ]
        let result = formatChatMLConversation(
            messages, appendAssistantPrefix: false
        )
        #expect(!result.contains("<|im_start|>assistant"))
        #expect(result.hasSuffix("<|im_end|>\n"))
    }

    @Test("Empty conversation with prefix")
    func emptyConversation() {
        let result = formatChatMLConversation([])
        #expect(result == "<|im_start|>assistant\n")
    }

    @Test("Empty conversation without prefix")
    func emptyConversationNoPrefix() {
        let result = formatChatMLConversation(
            [], appendAssistantPrefix: false
        )
        #expect(result.isEmpty)
    }
}

@Suite("Chat Utility Tests")
struct ChatUtilityTests {
    @Test("Default system prompt is non-empty")
    func defaultPrompt() {
        let prompt = defaultSystemPrompt()
        #expect(!prompt.isEmpty)
        #expect(prompt.contains("helpful"))
    }

    @Test("appendNoThink adds suffix")
    func noThinkSuffix() {
        let result = appendNoThink("Hello")
        #expect(result == "Hello /no_think")
    }

    @Test("appendNoThink with empty string")
    func noThinkEmpty() {
        let result = appendNoThink("")
        #expect(!result.isEmpty)
        #expect(result.contains("/no_think"))
    }

    @Test("ChatRole raw values match ChatML spec")
    func roleRawValues() {
        #expect(ChatRole.system.rawValue == "system")
        #expect(ChatRole.user.rawValue == "user")
        #expect(ChatRole.assistant.rawValue == "assistant")
    }
}
