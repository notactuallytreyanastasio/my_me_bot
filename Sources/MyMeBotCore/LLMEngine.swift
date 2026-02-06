import Foundation

// MARK: - LLM Engine Protocol

/// Protocol for LLM inference engines.
/// Real implementation wraps llama.cpp; mock implementation used in tests.
public protocol LLMEngine: Sendable {
    func generate(prompt: String, config: InferenceConfig) async throws -> String
}

// MARK: - Mock Engine for Testing

/// A mock LLM engine that returns predetermined responses.
/// Used in unit and integration tests to avoid loading a real model.
public struct MockLLMEngine: LLMEngine {
    private let response: String

    public init(response: String = "This is a mock generated post.") {
        self.response = response
    }

    public func generate(prompt: String, config: InferenceConfig) async throws -> String {
        response
    }
}
