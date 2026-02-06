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
        guard !text.isEmpty else { return }

        inputText = ""
        errorMessage = nil

        let userMessage = ChatMessage(
            role: .user,
            content: appendNoThink(text)
        )
        messages.append(userMessage)

        isGenerating = true
        defer { isGenerating = false }

        do {
            let systemMessage = ChatMessage(
                role: .system,
                content: defaultSystemPrompt()
            )
            let allMessages = [systemMessage] + messages
            let prompt = formatChatMLConversation(allMessages)

            let response = try await modelManager.generate(
                prompt: prompt, config: config
            )

            let cleaned = stripThinkingTags(response)
            let assistantMessage = ChatMessage(
                role: .assistant,
                content: cleaned
            )
            messages.append(assistantMessage)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clearChat() {
        messages.removeAll()
        errorMessage = nil
    }
}
