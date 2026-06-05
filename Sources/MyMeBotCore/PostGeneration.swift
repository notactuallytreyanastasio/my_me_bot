import Foundation

// MARK: - Bluesky Constants

public enum BlueskyLimits {
    public static let maxPostLength = 300
}

// MARK: - Prompt Formatting (Pure Functions)

/// Constructs a prompt for the LLM to generate a Bluesky post.
/// - Parameters:
///   - userContext: Description of the user's voice/style
///   - recentPosts: Recent posts for few-shot context
///   - topic: Optional topic to guide generation
/// - Returns: Formatted prompt string
public func formatBlueskyPrompt(
    userContext: String,
    recentPosts: [String],
    topic: String?
) -> String {
    var prompt = "You are a social media post writer. "
    prompt += "Write a short Bluesky post (max \(BlueskyLimits.maxPostLength) characters) "
    prompt += "in the following voice and style:\n\n"
    prompt += userContext + "\n\n"

    if !recentPosts.isEmpty {
        prompt += "Here are some example posts in this style:\n"
        for post in recentPosts.prefix(5) {
            prompt += "- \(post)\n"
        }
        prompt += "\n"
    }

    if let topic {
        prompt += "Write about: \(topic)\n\n"
    }

    prompt += "Post:"
    return prompt
}

// MARK: - Post Validation (Pure Functions)

/// Validates a generated post against Bluesky constraints.
/// - Parameters:
///   - post: The generated post text
///   - maxLength: Maximum allowed length (defaults to Bluesky limit)
/// - Returns: Validation result
public func validateGeneratedPost(
    _ post: String,
    maxLength: Int = BlueskyLimits.maxPostLength
) -> PostValidation {
    let trimmed = post.trimmingCharacters(in: .whitespacesAndNewlines)

    if trimmed.isEmpty {
        return .empty
    }

    if trimmed.count > maxLength {
        return .tooLong(characterCount: trimmed.count, limit: maxLength)
    }

    return .valid
}

/// Truncates text to fit within the Bluesky character limit.
/// Truncates at the last word boundary before the limit and appends an ellipsis.
/// - Parameter text: The text to truncate
/// - Returns: Truncated text within the limit
public func truncateToBlueskyLimit(_ text: String) -> String {
    let limit = BlueskyLimits.maxPostLength
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

    if trimmed.count <= limit {
        return trimmed
    }

    let truncationLimit = limit - 1 // Leave room for ellipsis
    let truncated = String(trimmed.prefix(truncationLimit))

    // Find last space to truncate at word boundary
    if let lastSpace = truncated.lastIndex(of: " ") {
        return String(truncated[truncated.startIndex ..< lastSpace]) + "\u{2026}"
    }

    return truncated + "\u{2026}"
}

// MARK: - Post Cleaning (Pure Functions)

/// Removes emoji characters from text.
public func stripEmoji(_ text: String) -> String {
    text.unicodeScalars
        .filter { !$0.properties.isEmoji || $0.value < 128 }
        .map { String($0) }
        .joined()
}

/// Removes hashtags (e.g. "#topic") from text.
public func stripHashtags(_ text: String) -> String {
    var result = text
    if let regex = try? NSRegularExpression(pattern: "#\\w+") {
        let range = NSRange(result.startIndex..., in: result)
        result = regex.stringByReplacingMatches(
            in: result, range: range, withTemplate: ""
        )
    }
    return result
        .replacingOccurrences(of: "  ", with: " ")
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

// MARK: - Post Processing (Pure Functions)

/// Processes raw LLM output into a validated post.
/// - Parameter raw: Raw text from the LLM
/// - Returns: Processed post with validation status
public func processGeneratedPost(_ raw: String) -> ProcessedPost {
    var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    cleaned = stripEmoji(cleaned)
    cleaned = stripHashtags(cleaned)
    let validation = validateGeneratedPost(cleaned)

    return ProcessedPost(
        text: cleaned,
        validation: validation,
        generatedAt: Date()
    )
}

/// Determines whether a post should be auto-published based on settings.
/// - Parameters:
///   - post: The processed post
///   - settings: User's posting settings
/// - Returns: true if the post should be auto-published
public func shouldAutoPost(
    _ post: ProcessedPost,
    settings: PostSettings
) -> Bool {
    guard settings.autoPostEnabled else {
        return false
    }

    if settings.requireValidation {
        return post.validation == .valid
    }

    return true
}

// MARK: - Qwen3 Output Cleaning

/// Strips Qwen3's thinking tags from generated output.
/// Qwen3 wraps internal reasoning in <think>...</think> tags
/// that must be removed before displaying or posting.
public func stripThinkingTags(_ text: String) -> String {
    // First strip closed <think>...</think> blocks
    let closedPattern = "<think>[\\s\\S]*?</think>"
    var result = text
    if let regex = try? NSRegularExpression(pattern: closedPattern) {
        let range = NSRange(result.startIndex..., in: result)
        result = regex.stringByReplacingMatches(
            in: result, range: range, withTemplate: ""
        )
    }
    // Then strip unclosed <think> (model ran out of tokens mid-thought)
    let unclosedPattern = "<think>[\\s\\S]*$"
    if let regex = try? NSRegularExpression(pattern: unclosedPattern) {
        let range = NSRange(result.startIndex..., in: result)
        result = regex.stringByReplacingMatches(
            in: result, range: range, withTemplate: ""
        )
    }
    return result.trimmingCharacters(in: .whitespacesAndNewlines)
}

// MARK: - Generation Request (Pure Functions)

/// A fully-formed generation request ready for the LLM engine.
public struct GenerationRequest: Equatable, Sendable {
    public let prompt: String
    public let config: InferenceConfig

    public init(prompt: String, config: InferenceConfig) {
        self.prompt = prompt
        self.config = config
    }
}

/// Builds a generation request from user context and settings.
public func buildGenerationRequest(
    config: InferenceConfig,
    userProfile: UserProfile,
    recentPosts: [String],
    topic: String?
) -> GenerationRequest {
    let userContext = "\(userProfile.displayName) (@\(userProfile.handle))"
        + " — \(userProfile.bio)"
    let prompt = formatBlueskyPrompt(
        userContext: userContext,
        recentPosts: recentPosts,
        topic: topic
    )
    return GenerationRequest(prompt: prompt, config: config)
}

// MARK: - AT Protocol Record (Pure Functions)

/// An AT Protocol post record ready for the Bluesky API.
public struct ATProtoRecord: Equatable, Sendable {
    public let text: String
    public let createdAt: String
    public let type: String

    public init(text: String, createdAt: String) {
        self.text = text
        self.createdAt = createdAt
        self.type = "app.bsky.feed.post"
    }
}

/// Builds an AT Protocol post record from text and timestamp.
public func buildPostRecord(
    text: String,
    createdAt: Date
) -> ATProtoRecord {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    let dateString = formatter.string(from: createdAt)
    return ATProtoRecord(text: text, createdAt: dateString)
}

// MARK: - End-to-End Generation Result

/// Result of the full generation pipeline.
public struct GenerationResult: Equatable, Sendable {
    public let post: ProcessedPost
    public let record: ATProtoRecord
    public let shouldPost: Bool

    public init(
        post: ProcessedPost,
        record: ATProtoRecord,
        shouldPost: Bool
    ) {
        self.post = post
        self.record = record
        self.shouldPost = shouldPost
    }
}

/// Processes raw LLM output through the full pipeline.
/// Strips thinking tags, cleans, truncates, validates,
/// builds AT Protocol record, and determines auto-post.
public func processLLMOutput(
    raw: String,
    settings: PostSettings
) -> GenerationResult {
    let stripped = cleanGemmaOutput(stripThinkingTags(raw))
    let post = processGeneratedPost(stripped)
    let record = buildPostRecord(
        text: post.text,
        createdAt: post.generatedAt
    )
    let autoPost = shouldAutoPost(post, settings: settings)

    return GenerationResult(
        post: post,
        record: record,
        shouldPost: autoPost
    )
}
