import Foundation

// MARK: - Inference Configuration

/// Pure value type for LLM inference parameters.
/// All fields are immutable — create a new config to change values.
public struct InferenceConfig: Equatable, Sendable {
    public let temperature: Float
    public let topP: Float
    public let maxTokens: Int
    public let repeatPenalty: Float

    public init(
        temperature: Float = 0.7,
        topP: Float = 0.9,
        maxTokens: Int = 300,
        repeatPenalty: Float = 1.1
    ) {
        self.temperature = temperature
        self.topP = topP
        self.maxTokens = maxTokens
        self.repeatPenalty = repeatPenalty
    }
}

// MARK: - Post Types

/// A raw post as parsed from a Bluesky export or Twitter archive.
public struct RawPost: Equatable, Sendable {
    public let text: String
    public let createdAt: Date
    public let isRepost: Bool

    public init(text: String, createdAt: Date, isRepost: Bool = false) {
        self.text = text
        self.createdAt = createdAt
        self.isRepost = isRepost
    }
}

/// A post after cleaning and validation.
public struct CleanedPost: Equatable, Sendable {
    public let text: String
    public let createdAt: Date

    public init(text: String, createdAt: Date) {
        self.text = text
        self.createdAt = createdAt
    }
}

/// A training pair for LoRA fine-tuning.
public struct TrainingPair: Equatable, Sendable {
    public let prompt: String
    public let completion: String

    public init(prompt: String, completion: String) {
        self.prompt = prompt
        self.completion = completion
    }
}

/// Result of validating a generated post.
public enum PostValidation: Equatable, Sendable {
    case valid
    case tooLong(characterCount: Int, limit: Int)
    case empty
    case containsProhibitedContent(reason: String)
}

/// A processed post ready for review or publishing.
public struct ProcessedPost: Equatable, Sendable {
    public let text: String
    public let validation: PostValidation
    public let generatedAt: Date

    public init(text: String, validation: PostValidation, generatedAt: Date) {
        self.text = text
        self.validation = validation
        self.generatedAt = generatedAt
    }
}

/// User profile for prompt construction.
public struct UserProfile: Equatable, Sendable {
    public let handle: String
    public let displayName: String
    public let bio: String

    public init(handle: String, displayName: String, bio: String) {
        self.handle = handle
        self.displayName = displayName
        self.bio = bio
    }
}

/// Settings controlling post behavior.
public struct PostSettings: Equatable, Sendable {
    public let autoPostEnabled: Bool
    public let requireValidation: Bool

    public init(autoPostEnabled: Bool = false, requireValidation: Bool = true) {
        self.autoPostEnabled = autoPostEnabled
        self.requireValidation = requireValidation
    }
}

// MARK: - Post Mode

public enum PostMode: Equatable, Sendable {
    case review
    case auto
}

// MARK: - ChatML Training Format

/// A single message in ChatML format.
public struct ChatMLMessage: Codable, Equatable, Sendable {
    public let role: String
    public let content: String

    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }
}

/// A ChatML training example (one JSONL line).
public struct ChatMLExample: Codable, Equatable, Sendable {
    public let messages: [ChatMLMessage]

    public init(messages: [ChatMLMessage]) {
        self.messages = messages
    }
}

// MARK: - LoRA Training Configuration

/// Configuration for LoRA fine-tuning via mlx_lm.lora.
/// Mirrors the YAML config format used by the training script.
public struct LoRAConfig: Equatable, Sendable {
    public let modelName: String
    public let rank: Int
    public let scale: Float
    public let dropout: Float
    public let iterations: Int
    public let learningRate: Float
    public let batchSize: Int
    public let gradAccumulationSteps: Int
    public let maxSeqLength: Int
    public let numLayers: Int?
    public let evalRatio: Float
    public let seed: Int

    public init(
        modelName: String = "Qwen/Qwen3-4B",
        rank: Int = 8,
        scale: Float = 20.0,
        dropout: Float = 0.0,
        iterations: Int = 25000,
        learningRate: Float = 1e-5,
        batchSize: Int = 1,
        gradAccumulationSteps: Int = 8,
        maxSeqLength: Int = 256,
        numLayers: Int? = nil,
        evalRatio: Float = 0.05,
        seed: Int = 42
    ) {
        self.modelName = modelName
        self.rank = rank
        self.scale = scale
        self.dropout = dropout
        self.iterations = iterations
        self.learningRate = learningRate
        self.batchSize = batchSize
        self.gradAccumulationSteps = gradAccumulationSteps
        self.maxSeqLength = maxSeqLength
        self.numLayers = numLayers
        self.evalRatio = evalRatio
        self.seed = seed
    }
}

// MARK: - Bluesky API Types

/// A page of posts from the Bluesky API.
public struct PostsPage: Equatable, Sendable {
    public let posts: [RawPost]
    public let cursor: String?

    public init(posts: [RawPost], cursor: String?) {
        self.posts = posts
        self.cursor = cursor
    }
}

/// A reference to a created post on Bluesky.
public struct PostRef: Equatable, Sendable {
    public let uri: String
    public let cid: String

    public init(uri: String, cid: String) {
        self.uri = uri
        self.cid = cid
    }
}

// MARK: - AT Protocol Session Types

/// Credentials for authenticating with a Bluesky PDS.
public struct ATProtoCredentials: Equatable, Sendable {
    public let identifier: String
    public let password: String

    public init(identifier: String, password: String) {
        self.identifier = identifier
        self.password = password
    }
}

/// An authenticated AT Protocol session.
public struct ATProtoSession: Equatable, Sendable {
    public let did: String
    public let handle: String
    public let accessJwt: String
    public let refreshJwt: String

    public init(
        did: String,
        handle: String,
        accessJwt: String,
        refreshJwt: String
    ) {
        self.did = did
        self.handle = handle
        self.accessJwt = accessJwt
        self.refreshJwt = refreshJwt
    }
}

/// Errors from AT Protocol operations.
public enum ATProtoError: Error, Equatable, Sendable {
    case authenticationFailed(String)
    case requestFailed(statusCode: Int)
    case invalidResponse
    case networkError(String)
}

// MARK: - LoRA Adapter Path

/// Builds the file path for a user's LoRA adapter.
public func adapterPath(
    for userID: String,
    in directory: URL
) -> URL {
    directory.appendingPathComponent("\(userID)-adapter.gguf")
}

// MARK: - Training Pipeline Result

/// Result of the full data preparation pipeline.
public struct TrainingDataResult: Equatable, Sendable {
    public let train: [TrainingPair]
    public let eval: [TrainingPair]
    public let stats: PipelineStats

    public init(
        train: [TrainingPair],
        eval: [TrainingPair],
        stats: PipelineStats
    ) {
        self.train = train
        self.eval = eval
        self.stats = stats
    }
}

// MARK: - Training Pipeline Stats

/// Statistics from running the data preparation pipeline.
public struct PipelineStats: Equatable, Sendable {
    public let totalRawPosts: Int
    public let afterCleaning: Int
    public let afterURLFilter: Int
    public let trainCount: Int
    public let evalCount: Int

    public init(
        totalRawPosts: Int,
        afterCleaning: Int,
        afterURLFilter: Int,
        trainCount: Int,
        evalCount: Int
    ) {
        self.totalRawPosts = totalRawPosts
        self.afterCleaning = afterCleaning
        self.afterURLFilter = afterURLFilter
        self.trainCount = trainCount
        self.evalCount = evalCount
    }
}
