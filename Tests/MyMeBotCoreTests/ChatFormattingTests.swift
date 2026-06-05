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

@Suite("Gemma Conversation Formatting Tests")
struct GemmaConversationTests {
    @Test("Single user message uses model prefix and gemma turns")
    func singleMessageWithPrefix() {
        let messages = [
            ChatMessage(role: .user, content: "Hello!")
        ]
        let result = formatGemmaConversation(messages)
        #expect(result.contains("<start_of_turn>user\nHello!<end_of_turn>"))
        #expect(result.hasSuffix("<start_of_turn>model\n"))
        // Gemma never emits ChatML tokens.
        #expect(!result.contains("<|im_start|>"))
    }

    @Test("Assistant role is rendered as model turn")
    func assistantRendersAsModel() {
        let messages = [
            ChatMessage(role: .user, content: "Hi"),
            ChatMessage(role: .assistant, content: "Hello!")
        ]
        let result = formatGemmaConversation(messages, appendModelPrefix: false)
        #expect(result.contains("<start_of_turn>model\nHello!<end_of_turn>"))
    }

    @Test("System message folds into the first user turn")
    func systemFoldedIntoFirstUser() {
        let messages = [
            ChatMessage(role: .system, content: "You are helpful."),
            ChatMessage(role: .user, content: "Hi")
        ]
        let result = formatGemmaConversation(messages)
        // No standalone system turn in Gemma's template.
        #expect(!result.contains("<start_of_turn>system"))
        #expect(
            result.contains(
                "<start_of_turn>user\nYou are helpful.\n\nHi<end_of_turn>"
            )
        )
    }

    @Test("Without model prefix ends on a closed turn")
    func withoutPrefix() {
        let messages = [
            ChatMessage(role: .user, content: "Hi")
        ]
        let result = formatGemmaConversation(
            messages, appendModelPrefix: false
        )
        #expect(!result.contains("<start_of_turn>model\n"))
        #expect(result.hasSuffix("<end_of_turn>\n"))
    }

    @Test("Empty conversation yields just the model prefix")
    func emptyConversation() {
        let result = formatGemmaConversation([])
        #expect(result == "<start_of_turn>model\n")
    }

    @Test("Trailing system with no user becomes a user turn")
    func trailingSystemBecomesUser() {
        let folded = foldSystemIntoFirstUser([
            ChatMessage(role: .system, content: "Be terse.")
        ])
        #expect(folded.count == 1)
        #expect(folded[0].role == .user)
        #expect(folded[0].content == "Be terse.")
    }
}

@Suite("Gemma Output Cleaning")
struct GemmaOutputCleaningTests {
    @Test("Truncates at earliest turn boundary")
    func earliestBoundaryTruncation() {
        let text = "Hello there<start_of_turn>extra<end_of_turn>"
        let result = truncateAtGemmaTurnBoundary(text)
        #expect(result == "Hello there")
    }

    @Test("Truncates at end_of_turn when it comes first")
    func endBoundaryFirst() {
        let text = "Answer<end_of_turn>\n<start_of_turn>user"
        let result = truncateAtGemmaTurnBoundary(text)
        #expect(result == "Answer")
    }

    @Test("No boundary returns text unchanged")
    func noBoundaryUnchanged() {
        let text = "Just a normal reply."
        #expect(truncateAtGemmaTurnBoundary(text) == text)
    }

    @Test("Drops hallucinated follow-up turn")
    func hallucinatedTurnDropped() {
        let raw = "The capital is Paris.<end_of_turn>\n"
            + "<start_of_turn>user\nWhat about Spain?<end_of_turn>"
        let result = cleanGemmaOutput(raw)
        #expect(result == "The capital is Paris.")
        #expect(!result.contains("Spain"))
    }

    @Test("Strays bos/eos tokens are removed")
    func strayControlTokensRemoved() {
        let raw = "<bos>Hi<eos> there<pad>"
        let result = stripGemmaControlTokens(raw)
        #expect(result == "Hi there")
        #expect(!result.contains("<bos>"))
        #expect(!result.contains("<eos>"))
        #expect(!result.contains("<pad>"))
    }

    @Test("stripLeadingModelRole removes a model\\n prefix")
    func stripModelRolePrefix() {
        let result = stripLeadingModelRole("model\nHello")
        #expect(result == "Hello")
    }

    @Test("stripLeadingModelRole trims leading whitespace first")
    func stripModelRoleAfterWhitespace() {
        let result = stripLeadingModelRole("\n\n  model\nHi")
        #expect(result == "Hi")
    }

    @Test("stripLeadingModelRole leaves 'modeling' untouched")
    func stripModelRoleSafety() {
        #expect(stripLeadingModelRole("modeling is fun") == "modeling is fun")
        #expect(stripLeadingModelRole("model ") == "model ")
    }

    @Test("cleanGemmaOutput cleans a full leak")
    func cleanFullLeak() {
        let raw = "<bos>model\nThe answer is 42.<end_of_turn>\n"
            + "<start_of_turn>user\nMore?<end_of_turn>"
        let result = cleanGemmaOutput(raw)
        #expect(result == "The answer is 42.")
    }

    @Test("cleanGemmaOutput is idempotent")
    func cleanIsIdempotent() {
        let raw = "<bos>model\nHello world.<end_of_turn>\n"
            + "<start_of_turn>user\nignored"
        let once = cleanGemmaOutput(raw)
        let twice = cleanGemmaOutput(once)
        #expect(once == twice)
    }

    @Test("cleanGemmaOutput is a no-op on clean markdown")
    func cleanMarkdownNoop() {
        let markdown = "# Title\n\nSome **bold** text and a list:\n"
            + "- one\n- two\n\n```swift\nlet x = 1\n```"
        #expect(cleanGemmaOutput(markdown) == markdown)
    }

    @Test("cleanGemmaOutput composes with stripThinkingTags")
    func composesWithThinkingTags() {
        let raw = "<think>reasoning</think>The result.<end_of_turn>"
        let result = cleanGemmaOutput(stripThinkingTags(raw))
        #expect(result == "The result.")
    }
}

@Suite("Context Windowing")
struct ContextWindowingTests {
    private func system() -> ChatMessage {
        ChatMessage(role: .system, content: "You are helpful.")
    }

    @Test("estimateTokenCount over-estimates")
    func estimateOverEstimates() {
        // A short word like "hi" is well under the overhead estimate.
        let estimate = estimateTokenCount("hi")
        #expect(estimate >= gemmaTurnOverheadTokens)
        #expect(estimate > 2)
    }

    @Test("estimateTokenCount grows with length")
    func estimateGrows() {
        let small = estimateTokenCount("a")
        let large = estimateTokenCount(String(repeating: "a", count: 100))
        #expect(large > small)
    }

    @Test("windowConversation keeps system first")
    func keepsSystemFirst() {
        let messages = [
            ChatMessage(role: .user, content: "Hi"),
            ChatMessage(role: .assistant, content: "Hello")
        ]
        let result = windowConversation(
            system: system(), messages: messages, budgetTokens: 10000
        )
        #expect(result.first?.role == .system)
    }

    @Test("Fits within budget keeps everything")
    func fitsKeepsAll() {
        let messages = [
            ChatMessage(role: .user, content: "Hi"),
            ChatMessage(role: .assistant, content: "Hello"),
            ChatMessage(role: .user, content: "How are you?")
        ]
        let result = windowConversation(
            system: system(), messages: messages, budgetTokens: 100000
        )
        #expect(result.count == 4)
    }

    @Test("Never starts on an assistant turn")
    func neverStartsOnAssistant() {
        // Many small turns; budget tight enough to drop the oldest.
        let messages = [
            ChatMessage(role: .user, content: String(repeating: "x", count: 200)),
            ChatMessage(role: .assistant, content: String(repeating: "y", count: 200)),
            ChatMessage(role: .user, content: String(repeating: "z", count: 200)),
            ChatMessage(role: .assistant, content: String(repeating: "w", count: 200))
        ]
        let result = windowConversation(
            system: system(), messages: messages, budgetTokens: 300
        )
        // First non-system message must be a user turn.
        if result.count > 1 {
            #expect(result[1].role == .user)
        }
    }

    @Test("Drops whole pairs from the oldest end")
    func dropsWholePairs() {
        let big = String(repeating: "q", count: 350)
        let messages = [
            ChatMessage(role: .user, content: big),
            ChatMessage(role: .assistant, content: big),
            ChatMessage(role: .user, content: "recent question")
        ]
        // Budget allows system + the latest user turn but not the old pair.
        let result = windowConversation(
            system: system(), messages: messages, budgetTokens: 120
        )
        #expect(result.first?.role == .system)
        #expect(result.last?.content == "recent question")
        #expect(!result.contains { $0.content == big })
    }

    @Test("Fallback to system plus last user when a turn overflows")
    func fallbackOnOverflow() {
        let huge = String(repeating: "h", count: 100000)
        let messages = [
            ChatMessage(role: .user, content: "earlier"),
            ChatMessage(role: .assistant, content: huge),
            ChatMessage(role: .user, content: "the latest")
        ]
        let result = windowConversation(
            system: system(), messages: messages, budgetTokens: 50
        )
        #expect(result.count == 2)
        #expect(result[0].role == .system)
        #expect(result[1].role == .user)
        #expect(result[1].content == "the latest")
    }

    @Test("chatSystemPrompt mentions Markdown")
    func chatPromptHasMarkdown() {
        let prompt = chatSystemPrompt()
        #expect(prompt.contains("Markdown"))
        #expect(!prompt.isEmpty)
    }
}
