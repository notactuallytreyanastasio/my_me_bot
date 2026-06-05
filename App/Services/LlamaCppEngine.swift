import Foundation
import llama
import MyMeBotCore

enum LlamaCppError: Error, LocalizedError, Sendable {
    case modelLoadFailed(path: String)
    case contextCreationFailed
    case tokenizationFailed
    case generationFailed(String)

    var errorDescription: String? {
        switch self {
        case let .modelLoadFailed(path):
            return "Failed to load model at: \(path)"
        case .contextCreationFailed:
            return "Failed to create llama context"
        case .tokenizationFailed:
            return "Tokenization failed"
        case let .generationFailed(reason):
            return "Generation failed: \(reason)"
        }
    }
}

final class LlamaCppEngine: @unchecked Sendable {
    private var model: OpaquePointer?
    private var context: OpaquePointer?
    private var vocab: OpaquePointer?
    private var stopTokens: Set<llama_token> = []

    init(modelPath: String) {
        llama_backend_init()
        print("[LLM] Loading model: \(modelPath)")

        var modelParams = llama_model_default_params()
        modelParams.use_mmap = true
        // Offload all layers to Metal. Gemma 4 E4B (~5GB Q4_K_M) fits
        // fully on the GPU of an 8GB iPhone 17 Pro, unlike Qwen3-8B
        // which needed a 30/37 split. llama.cpp clamps to the model's
        // actual layer count.
        modelParams.n_gpu_layers = 99

        guard let loadedModel = llama_model_load_from_file(
            modelPath, modelParams
        ) else {
            print("[LLM] Failed to load model")
            return
        }
        self.model = loadedModel
        self.vocab = llama_model_get_vocab(loadedModel)
        print("[LLM] Model loaded, creating context...")

        var ctxParams = llama_context_default_params()
        // Gemma 4 E4B supports 128K natively, but on-device the limit is
        // KV-cache memory. 16K costs ~483MB (F16) on top of the ~5GB
        // weights — comfortable in the 8GB budget. Cheap because Gemma's
        // 5:1 sliding-window design caps 35 of 42 layers at a 512-token
        // window (~35MB fixed); only the 7 global layers scale with n_ctx.
        ctxParams.n_ctx = 16384
        ctxParams.n_batch = 512
        ctxParams.flash_attn_type = LLAMA_FLASH_ATTN_TYPE_DISABLED

        guard let ctx = llama_init_from_model(loadedModel, ctxParams) else {
            print("[LLM] Failed to create context")
            return
        }
        self.context = ctx
        print("[LLM] Context created successfully")

        if let vocab = self.vocab {
            populateStopTokens(vocab: vocab)
        }
    }

    private func populateStopTokens(vocab: OpaquePointer) {
        stopTokens.insert(llama_vocab_eos(vocab))
        let eot = llama_vocab_eot(vocab)
        if eot != LLAMA_TOKEN_NULL { stopTokens.insert(eot) }
        for marker in ["<end_of_turn>", "<start_of_turn>"] {
            if let single = singleTokenID(for: marker, vocab: vocab) {
                stopTokens.insert(single)
            }
        }
        print("[LLM] stop tokens: \(stopTokens)")
    }

    private func singleTokenID(
        for marker: String,
        vocab: OpaquePointer
    ) -> llama_token? {
        let maxTokens = Int32(marker.utf8.count + 1)
        var tokens = [llama_token](
            repeating: 0, count: Int(maxTokens)
        )
        let count = llama_tokenize(
            vocab, marker, Int32(marker.utf8.count),
            &tokens, maxTokens, false, true
        )
        return count == 1 ? tokens[0] : nil
    }

    deinit {
        if let context { llama_free(context) }
        if let model { llama_model_free(model) }
        llama_backend_free()
    }

    var isLoaded: Bool {
        model != nil && context != nil && vocab != nil
    }
}

// MARK: - Synchronous Generation

extension LlamaCppEngine {
    func generateSync(
        prompt: String,
        config: InferenceConfig
    ) throws -> String {
        guard let context, let vocab else {
            throw LlamaCppError.generationFailed(
                "Model not loaded"
            )
        }

        // Clear KV cache so each generation starts fresh
        guard let memory = llama_get_memory(context) else {
            throw LlamaCppError.generationFailed(
                "Failed to get memory handle"
            )
        }
        llama_memory_clear(memory, true)

        print("[LLM] Tokenizing prompt (\(prompt.count) chars)")
        var tokens = try tokenize(prompt, vocab: vocab)
        print("[LLM] Tokenized: \(tokens.count) tokens")

        let sampler = buildSampler(config: config)
        defer { llama_sampler_free(sampler) }

        print("[LLM] Decoding prompt...")
        var batch = llama_batch_get_one(
            &tokens, Int32(tokens.count)
        )
        let decodeResult = llama_decode(context, batch)
        guard decodeResult == 0 else {
            throw LlamaCppError.generationFailed(
                "Decode failed: \(decodeResult)"
            )
        }

        let output = try generateTokens(
            sampler: sampler, context: context,
            vocab: vocab, maxTokens: config.maxTokens
        )
        print("[LLM] Done: \(output.count) chars")
        return output
    }

    private func generateTokens(
        sampler: UnsafeMutablePointer<llama_sampler>?,
        context: OpaquePointer,
        vocab: OpaquePointer,
        maxTokens: Int
    ) throws -> String {
        print("[LLM] Generating tokens...")
        var output = ""

        for i in 0 ..< maxTokens {
            let newToken = llama_sampler_sample(sampler, context, -1)
            if isStopToken(newToken, vocab: vocab) { break }

            if !appendPiece(newToken, vocab: vocab, into: &output, index: i) {
                break
            }
            try decodeStep(newToken, context: context, index: i)
        }

        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Appends the token's piece to `output` unless it is a control token.
    /// Returns false when a Gemma stop marker was found and generation
    /// should stop (output is truncated before the marker).
    private func appendPiece(
        _ token: llama_token,
        vocab: OpaquePointer,
        into output: inout String,
        index: Int
    ) -> Bool {
        if llama_vocab_is_control(vocab, token) { return true }

        let piece = tokenToString(token, vocab: vocab)
        let tail = String(output.suffix(32)) + piece
        if let range = gemmaStopRange(in: tail) {
            let keep = tail.distance(from: tail.startIndex, to: range.lowerBound)
            let prefixLen = output.count - min(output.count, 32)
            output = String(output.prefix(prefixLen + keep))
            return false
        }
        output += piece

        if index < 5 || index.isMultiple(of: 50) {
            print("[LLM] Token \(index): \(piece)")
        }
        return true
    }

    private func decodeStep(
        _ token: llama_token,
        context: OpaquePointer,
        index: Int
    ) throws {
        var nextToken = token
        var batch = llama_batch_get_one(&nextToken, 1)
        guard llama_decode(context, batch) == 0 else {
            throw LlamaCppError.generationFailed(
                "Decode failed at token \(index)"
            )
        }
    }

    private func isStopToken(_ token: llama_token, vocab: OpaquePointer) -> Bool {
        llama_vocab_is_eog(vocab, token) || stopTokens.contains(token)
    }

    /// Finds the earliest "<end_of_turn>" or "<start_of_turn>" literal.
    private func gemmaStopRange(in tail: String) -> Range<String.Index>? {
        let markers = ["<end_of_turn>", "<start_of_turn>"]
        var earliest: Range<String.Index>?
        for marker in markers {
            guard let range = tail.range(of: marker) else { continue }
            guard let current = earliest else { earliest = range; continue }
            if range.lowerBound < current.lowerBound { earliest = range }
        }
        return earliest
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
        llama_sampler_chain_add(
            sampler,
            llama_sampler_init_dist(
                UInt32.random(in: 0 ... UInt32.max)
            )
        )
        return sampler
    }

    private func tokenize(
        _ prompt: String,
        vocab: OpaquePointer
    ) throws -> [llama_token] {
        let maxTokens = Int32(prompt.utf8.count + 1)
        var tokens = [llama_token](
            repeating: 0, count: Int(maxTokens)
        )
        let count = llama_tokenize(
            vocab, prompt, Int32(prompt.utf8.count),
            &tokens, maxTokens, true, true
        )
        guard count > 0 else {
            throw LlamaCppError.tokenizationFailed
        }
        return Array(tokens.prefix(Int(count)))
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

// MARK: - LLMEngine Protocol

extension LlamaCppEngine: LLMEngine {
    func generate(
        prompt: String,
        config: InferenceConfig
    ) async throws -> String {
        try generateSync(prompt: prompt, config: config)
    }
}
