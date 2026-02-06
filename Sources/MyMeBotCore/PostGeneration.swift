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

// MARK: - Post Processing (Pure Functions)

/// Processes raw LLM output into a validated post.
/// - Parameter raw: Raw text from the LLM
/// - Returns: Processed post with validation status
public func processGeneratedPost(_ raw: String) -> ProcessedPost {
    let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    let truncated = truncateToBlueskyLimit(cleaned)
    let validation = validateGeneratedPost(truncated)

    return ProcessedPost(
        text: truncated,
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
