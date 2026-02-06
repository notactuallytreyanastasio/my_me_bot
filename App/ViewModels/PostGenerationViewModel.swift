import Foundation
import MyMeBotCore
import Observation

@MainActor
@Observable
final class PostGenerationViewModel {
    var generatedPost: ProcessedPost?
    var isGenerating = false
    var errorMessage: String?

    private let modelManager: ModelManager

    init(modelManager: ModelManager) {
        self.modelManager = modelManager
    }

    func generatePost(topic: String? = nil) async {
        isGenerating = true
        errorMessage = nil
        generatedPost = nil

        do {
            // Match the LoRA training format: ChatML with
            // training prompt as user message, no system prompt.
            // The model was fine-tuned on this exact format.
            var userMessage = trainingPrompts[0]
                + " Never use emoji. Never use hashtags."
            if let topic, !topic.isEmpty {
                userMessage += "\n\nTopic: \(topic)"
            }
            userMessage = appendNoThink(userMessage)

            let messages = [
                ChatMessage(role: .user, content: userMessage)
            ]
            let prompt = formatChatMLConversation(messages)

            // Use the bobby_posts inference config for
            // natural-sounding posts
            let config = InferenceConfig(
                temperature: 0.95,
                topP: 0.9,
                maxTokens: 280,
                repeatPenalty: 1.1
            )

            let raw = try await modelManager.generate(
                prompt: prompt, config: config
            )

            let result = processLLMOutput(
                raw: raw,
                settings: PostSettings(
                    autoPostEnabled: false,
                    requireValidation: true
                )
            )
            generatedPost = result.post
        } catch {
            errorMessage = error.localizedDescription
        }

        isGenerating = false
    }

    func clearPost() {
        generatedPost = nil
        errorMessage = nil
    }
}
