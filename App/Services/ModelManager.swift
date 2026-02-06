import Foundation
import MyMeBotCore
import Observation

@Observable
final class ModelManager: @unchecked Sendable {
    var isLoaded = false
    var isLoading = false
    var loadError: String?
    var isAdapterLoaded = false
    var adapterPath: String?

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

    func loadAdapter(at path: String, scale: Float = 1.0) {
        adapterPath = path
        isAdapterLoaded = true
        _ = scale
    }

    func unloadAdapter() {
        adapterPath = nil
        isAdapterLoaded = false
    }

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
    case adapterLoadFailed(String)

    var errorDescription: String? {
        switch self {
        case .modelNotLoaded:
            return "Model not loaded. Download and load the model first."
        case let .adapterLoadFailed(reason):
            return "Failed to load LoRA adapter: \(reason)"
        }
    }
}
