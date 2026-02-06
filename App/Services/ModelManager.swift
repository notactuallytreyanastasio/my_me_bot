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
    private let inferenceQueue = DispatchQueue(
        label: "com.mymebot.inference"
    )

    func loadModel(at path: String) async {
        isLoading = true
        loadError = nil

        let eng: LlamaCppEngine = await withCheckedContinuation { cont in
            inferenceQueue.async {
                let loaded = LlamaCppEngine(modelPath: path)
                cont.resume(returning: loaded)
            }
        }
        if eng.isLoaded {
            engine = eng
            isLoaded = true
            print("[Model] Ready")
        } else {
            loadError = "Failed to load model at: \(path)"
            print("[Model] Failed to load")
        }

        isLoading = false
    }

    func generate(
        prompt: String,
        config: InferenceConfig = InferenceConfig()
    ) async throws -> String {
        guard let engine = engine as? LlamaCppEngine else {
            throw ModelManagerError.modelNotLoaded
        }
        return try await withCheckedThrowingContinuation { cont in
            inferenceQueue.async {
                do {
                    let result = try engine.generateSync(
                        prompt: prompt, config: config
                    )
                    cont.resume(returning: result)
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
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
