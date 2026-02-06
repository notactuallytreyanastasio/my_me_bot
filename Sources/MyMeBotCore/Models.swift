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
