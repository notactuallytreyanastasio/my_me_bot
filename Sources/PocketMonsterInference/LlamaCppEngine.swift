import Foundation
import Llama
import PocketMonsterCore

/// Errors that can occur during LLM inference.
public enum LlamaCppError: Error, Sendable {
    case modelLoadFailed(path: String)
    case contextCreationFailed
    case tokenizationFailed
    case generationFailed(String)
}

/// Real LLM inference engine wrapping llama.cpp via mattt/llama.swift.
/// This is the side-effect boundary — all heavy lifting happens here.
/// Business logic stays in PocketMonsterCore as pure functions.
public final class LlamaCppEngine: @unchecked Sendable {
    private var model: OpaquePointer?
    private var context: OpaquePointer?
    private let modelPath: String
    private let contextSize: UInt32
    private let batchSize: UInt32
    private let threadCount: Int32

    public init(
        modelPath: String,
        contextSize: UInt32 = 2048,
        batchSize: UInt32 = 512,
        threadCount: Int32 = 4
    ) {
        self.modelPath = modelPath
        self.contextSize = contextSize
        self.batchSize = batchSize
        self.threadCount = threadCount
    }

    deinit {
        if let context {
            llama_free(context)
        }
        if let model {
            llama_model_free(model)
        }
    }

    /// Loads the model from disk. Call this before generate().
    public func loadModel() throws {
        llama_backend_init()

        var modelParams = llama_model_default_params()
        modelParams.use_mmap = true

        guard let loadedModel = llama_model_load_from_file(
            modelPath,
            modelParams
        ) else {
            throw LlamaCppError.modelLoadFailed(path: modelPath)
        }
        model = loadedModel

        var ctxParams = llama_context_default_params()
        ctxParams.n_ctx = contextSize
        ctxParams.n_batch = batchSize
        ctxParams.n_threads = threadCount

        guard let ctx = llama_init_from_model(loadedModel, ctxParams) else {
            throw LlamaCppError.contextCreationFailed
        }
        context = ctx
    }

    /// Loads a LoRA adapter on top of the base model.
    public func loadLoRAAdapter(
        path: String,
        scale: Float = 1.0
    ) throws {
        guard let model else {
            throw LlamaCppError.generationFailed(
                "Model not loaded. Call loadModel() first."
            )
        }

        let adapter = llama_adapter_lora_init(model, path)
        guard let adapter else {
            throw LlamaCppError.generationFailed(
                "Failed to load LoRA adapter: \(path)"
            )
        }

        let result = llama_set_adapter_lora(context, adapter, scale)
        if result != 0 {
            throw LlamaCppError.generationFailed(
                "Failed to set LoRA adapter, error code: \(result)"
            )
        }
    }
}

// MARK: - Tokenization & Sampling Helpers

extension LlamaCppEngine {
    private func tokenize(
        _ prompt: String,
        model: OpaquePointer
    ) throws -> [llama_token] {
        let maxTokens = Int32(prompt.utf8.count + 1)
        var tokens = [llama_token](repeating: 0, count: Int(maxTokens))
        let count = llama_tokenize(
            model, prompt, Int32(prompt.utf8.count),
            &tokens, maxTokens, true, false
        )
        let numTokens = Int(count)
        guard numTokens > 0 else {
            throw LlamaCppError.tokenizationFailed
        }
        return Array(tokens.prefix(numTokens))
    }

    private func buildSampler(
        config: InferenceConfig
    ) -> UnsafeMutablePointer<llama_sampler>? {
        let sampler = llama_sampler_chain_init(
            llama_sampler_chain_default_params()
        )
        llama_sampler_chain_add(
            sampler,
            llama_sampler_init_temp(config.temperature)
        )
        llama_sampler_chain_add(
            sampler,
            llama_sampler_init_top_p(config.topP, 1)
        )
        llama_sampler_chain_add(
            sampler,
            llama_sampler_init_penalties(
                64, config.repeatPenalty, 0.0, 0.0
            )
        )
        return sampler
    }

    private func tokenToString(
        _ token: llama_token,
        vocab: OpaquePointer
    ) -> String {
        var buf = [CChar](repeating: 0, count: 256)
        let len = llama_token_to_piece(
            vocab, token, &buf, Int32(buf.count), 0, false
        )
        guard len > 0 else { return "" }
        return String(
            bytes: buf.prefix(Int(len)).map { UInt8(bitPattern: $0) },
            encoding: .utf8
        ) ?? ""
    }
}

// MARK: - LLMEngine Protocol Conformance

extension LlamaCppEngine: LLMEngine {
    public func generate(
        prompt: String,
        config: InferenceConfig
    ) async throws -> String {
        guard let model, let context else {
            throw LlamaCppError.generationFailed(
                "Model not loaded. Call loadModel() first."
            )
        }

        var tokens = try tokenize(prompt, model: model)
        let sampler = buildSampler(config: config)
        defer { llama_sampler_free(sampler) }

        var batch = llama_batch_get_one(&tokens, Int32(tokens.count))
        guard llama_decode(context, batch) == 0 else {
            throw LlamaCppError.generationFailed("Failed to decode prompt")
        }

        var output = ""
        guard let vocab = llama_model_get_vocab(model) else {
            throw LlamaCppError.generationFailed(
                "Failed to get model vocabulary"
            )
        }
        let eosToken = llama_vocab_eos(vocab)

        for _ in 0 ..< config.maxTokens {
            let newToken = llama_sampler_sample(sampler, context, -1)
            if newToken == eosToken { break }

            output += tokenToString(newToken, vocab: vocab)

            var nextToken = newToken
            batch = llama_batch_get_one(&nextToken, 1)
            guard llama_decode(context, batch) == 0 else {
                throw LlamaCppError.generationFailed(
                    "Failed to decode generated token"
                )
            }
        }

        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
