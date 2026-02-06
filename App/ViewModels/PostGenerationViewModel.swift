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

    func generatePost(
        userProfile: UserProfile? = nil,
        topic: String? = nil
    ) async {
        isGenerating = true
        errorMessage = nil
        generatedPost = nil

        do {
            let profile = userProfile ?? UserProfile(
                handle: "user.bsky.social",
                displayName: "User",
                bio: "A creative person who posts interesting things."
            )
            let request = buildGenerationRequest(
                config: InferenceConfig(
                    temperature: 0.8,
                    topP: 0.9,
                    maxTokens: 300,
                    repeatPenalty: 1.1
                ),
                userProfile: profile,
                recentPosts: [],
                topic: topic
            )

            let raw = try await modelManager.generate(
                prompt: request.prompt,
                config: request.config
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
