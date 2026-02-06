import Foundation
import MyMeBotCore
import Observation

@Observable
final class ModelManager: @unchecked Sendable {
    var isLoaded = false
    var isLoading = false
    var loadError: String?

    private var engine: (any LLMEngine)?

    func loadModel(at path: String) async {
        isLoading = true
        loadError = nil

        do {
            engine = try Self.createEngine(modelPath: path)
            isLoaded = true
        } catch {
            loadError = error.localizedDescription
        }

        isLoading = false
    }

    func generate(
        prompt: String,
        config: InferenceConfig = InferenceConfig()
    ) async throws -> String {
        guard let engine else {
            throw ModelManagerError.modelNotLoaded
        }
        return try await engine.generate(
            prompt: prompt, config: config
        )
    }

    /// Creates the appropriate engine for the current build target.
    /// On-device: override this to return LlamaCppEngine.
    /// Default: returns MockLLMEngine for development/simulator.
    private static func createEngine(
        modelPath _: String
    ) throws -> any LLMEngine {
        MockLLMEngine(
            response: "Hello! I'm MyMeBot running on your device. "
                + "This is a mock response for development. "
                + "On a real device with the model loaded, "
                + "Qwen3-4B would generate text here."
        )
    }
}

enum ModelManagerError: Error, LocalizedError {
    case modelNotLoaded

    var errorDescription: String? {
        switch self {
        case .modelNotLoaded:
            return "Model is not loaded. Download and load the model first."
        }
    }
}
