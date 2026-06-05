import Foundation
import MyMeBotCore
import Observation

@MainActor
@Observable
final class ChatViewModel {
    var messages: [ChatMessage] = []
    var inputText = ""
    var isGenerating = false
    var errorMessage: String?
    var lastFailedInput: String?

    private let modelManager: ModelManager
    private let config: InferenceConfig

    init(
        modelManager: ModelManager,
        config: InferenceConfig = InferenceConfig(
            temperature: 0.7,
            topP: 0.9,
            maxTokens: 512,
            repeatPenalty: 1.1
        )
    ) {
        self.modelManager = modelManager
        self.config = config
    }

    func sendMessage() async {
        let text = inputText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        print("[Chat] sendMessage called, text: '\(text)'")
        guard !text.isEmpty else { return }

        inputText = ""
        errorMessage = nil

        let userMessage = ChatMessage(
            role: .user,
            content: text
        )
        messages.append(userMessage)
        print("[Chat] User message appended, count: \(messages.count)")

        isGenerating = true
        defer { isGenerating = false }

        await generateAndAppend(failedInput: text)
    }

    func retryLast() async {
        guard !isGenerating else { return }
        guard let text = lastFailedInput else { return }

        errorMessage = nil
        isGenerating = true
        defer { isGenerating = false }

        await generateAndAppend(failedInput: text)
    }

    /// Builds a windowed Gemma prompt, generates, cleans the output, and
    /// appends the assistant turn. On empty output, records a retry hint
    /// rather than appending an empty message.
    private func generateAndAppend(failedInput: String) async {
        do {
            let systemMessage = ChatMessage(
                role: .system,
                content: chatSystemPrompt()
            )
            let budget = gemmaContextWindowTokens
                - config.maxTokens
                - gemmaSafetyMarginTokens
            let windowed = windowConversation(
                system: systemMessage,
                messages: messages,
                budgetTokens: budget
            )
            let prompt = formatGemmaConversation(windowed)
            print("[Chat] Prompt length: \(prompt.count)")

            let response = try await modelManager.generate(
                prompt: prompt, config: config
            )
            print("[Chat] Response: \(response.prefix(100))")

            let cleaned = cleanGemmaOutput(stripThinkingTags(response))
            if cleaned.isEmpty {
                errorMessage = "No response — tap Retry"
                lastFailedInput = failedInput
                return
            }
            let assistantMessage = ChatMessage(
                role: .assistant,
                content: cleaned
            )
            messages.append(assistantMessage)
            lastFailedInput = nil
        } catch {
            print("[Chat] Error: \(error)")
            errorMessage = error.localizedDescription
            lastFailedInput = failedInput
        }
    }

    func clearChat() {
        messages.removeAll()
        errorMessage = nil
        lastFailedInput = nil
    }
}
