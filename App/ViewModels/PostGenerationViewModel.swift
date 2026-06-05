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
            // Match the LoRA training format: training prompt as the
            // user message, no system prompt. The voice LoRA is trained
            // on this exact format using Gemma's chat template.
            var userMessage = trainingPrompts[0]
                + " Never use emoji. Never use hashtags."
            if let topic, !topic.isEmpty {
                userMessage += "\n\nTopic: \(topic)"
            }

            let messages = [
                ChatMessage(role: .user, content: userMessage)
            ]
            let prompt = formatGemmaConversation(messages)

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
