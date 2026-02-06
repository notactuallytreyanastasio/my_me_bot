import Foundation

// MARK: - Post Parsing (Pure Functions)

/// Minimum post length to include in training data.
public let minimumPostLength = 10

/// Parses a Bluesky JSON export into raw posts.
/// - Parameter json: Raw JSON data from a Bluesky export
/// - Returns: Array of parsed posts
/// - Throws: DecodingError if the JSON format is invalid
public func parseBlueskyExport(json: Data) throws -> [RawPost] {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601

    let export = try decoder.decode(BlueskyExport.self, from: json)

    return export.posts.map { entry in
        RawPost(
            text: entry.text,
            createdAt: entry.createdAt,
            isRepost: entry.isRepost ?? false
        )
    }
}

/// Parses a Twitter archive JSON into raw posts.
/// - Parameter json: Raw JSON data from a Twitter archive
/// - Returns: Array of parsed posts
/// - Throws: DecodingError if the JSON format is invalid
public func parseTwitterArchive(json: Data) throws -> [RawPost] {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
        let container = try decoder.singleValueContainer()
        let dateString = try container.decode(String.self)
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE MMM dd HH:mm:ss Z yyyy"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        guard let date = formatter.date(from: dateString) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Cannot decode Twitter date: \(dateString)"
            )
        }
        return date
    }

    let archive = try decoder.decode(TwitterArchive.self, from: json)

    return archive.tweets.map { tweet in
        RawPost(
            text: tweet.fullText,
            createdAt: tweet.createdAt,
            isRepost: tweet.fullText.hasPrefix("RT @")
        )
    }
}

// MARK: - Post Cleaning (Pure Functions)

/// Cleans a raw post for training. Returns nil if the post should be filtered out.
/// - Parameter post: Raw post to clean
/// - Returns: Cleaned post, or nil if filtered
public func cleanPost(_ post: RawPost) -> CleanedPost? {
    // Filter out reposts
    if post.isRepost {
        return nil
    }

    let trimmed = post.text.trimmingCharacters(in: .whitespacesAndNewlines)

    // Filter out empty or too-short posts
    if trimmed.count < minimumPostLength {
        return nil
    }

    return CleanedPost(text: trimmed, createdAt: post.createdAt)
}

/// Varied prompts for ChatML training data.
/// Prompt variety helps the model generalize to new contexts
/// rather than overfitting to a single instruction format.
public let trainingPrompts: [String] = [
    "Write a tweet in your authentic voice. "
        + "Skew towards personable and caring/empathetic "
        + "but also a little chaotic. Observations are good "
        + "for random posts, but storytelling in 300 characters "
        + "is welcome too. Humor is encouraged, and you have "
        + "lived a funny strange life."
]

/// Selects a training prompt deterministically based on an index.
/// Uses modular arithmetic to cycle through prompts evenly.
public func selectTrainingPrompt(index: Int) -> String {
    trainingPrompts[index % trainingPrompts.count]
}

/// Formats a cleaned post as a training pair for LoRA fine-tuning.
/// Uses varied prompts to help the model generalize.
/// - Parameters:
///   - post: Cleaned post
///   - index: Index for deterministic prompt selection
/// - Returns: Training pair with varied instruction prompt and completion
public func formatAsTrainingPair(
    _ post: CleanedPost,
    index: Int = 0
) -> TrainingPair {
    let prompt = selectTrainingPrompt(index: index)
    return TrainingPair(prompt: prompt, completion: post.text)
}

/// Checks whether a post is URL-heavy (more URL than content).
/// Posts dominated by URLs are poor training data for voice mimicry.
public func isURLHeavy(_ text: String) -> Bool {
    let urlPattern = "https?://\\S+"
    guard let regex = try? NSRegularExpression(
        pattern: urlPattern
    ) else {
        return false
    }
    let range = NSRange(text.startIndex..., in: text)
    let matches = regex.matches(in: text, range: range)
    let urlCharCount = matches.reduce(0) { total, match in
        total + match.range.length
    }
    let textLength = text.count
    guard textLength > 0 else { return false }
    return Float(urlCharCount) / Float(textLength) > 0.5
}

/// Enhanced post cleaning with URL-heavy filtering.
/// Returns nil if the post should be excluded from training data.
public func cleanPostForTraining(_ post: RawPost) -> CleanedPost? {
    guard let cleaned = cleanPost(post) else { return nil }
    if isURLHeavy(cleaned.text) { return nil }
    return cleaned
}

/// Splits training pairs into train and eval sets deterministically.
/// - Parameters:
///   - pairs: All training pairs
///   - evalRatio: Fraction reserved for evaluation (0.0 to 1.0)
/// - Returns: Tuple of (train, eval) arrays
public func splitDataset(
    _ pairs: [TrainingPair],
    evalRatio: Float = 0.1
) -> (train: [TrainingPair], eval: [TrainingPair]) {
    guard !pairs.isEmpty else {
        return (train: [], eval: [])
    }
    let evalCount = max(1, Int(Float(pairs.count) * evalRatio))
    let trainCount = pairs.count - evalCount

    let train = Array(pairs.prefix(trainCount))
    let eval = Array(pairs.suffix(evalCount))

    return (train: train, eval: eval)
}

// MARK: - ChatML Serialization (Pure Functions)

/// Converts a training pair to ChatML format.
/// This is the format expected by mlx_lm.lora for training.
public func toChatML(_ pair: TrainingPair) -> ChatMLExample {
    ChatMLExample(messages: [
        ChatMLMessage(role: "user", content: pair.prompt),
        ChatMLMessage(role: "assistant", content: pair.completion)
    ])
}

/// Serializes a ChatML example to a single JSON line.
public func chatMLToJSONLine(
    _ example: ChatMLExample
) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let data = try encoder.encode(example)
    guard let line = String(data: data, encoding: .utf8) else {
        throw TrainingDataError.serializationFailed
    }
    return line
}

/// Serializes an array of training pairs to JSONL format.
public func trainingPairsToJSONL(
    _ pairs: [TrainingPair]
) throws -> String {
    try pairs.enumerated().map { index, pair in
        let chatML = toChatML(
            formatAsTrainingPair(
                CleanedPost(
                    text: pair.completion,
                    createdAt: Date()
                ),
                index: index
            )
        )
        return try chatMLToJSONLine(chatML)
    }.joined(separator: "\n")
}

/// Errors from the training data pipeline.
public enum TrainingDataError: Error, Sendable {
    case serializationFailed
    case noTrainingData
}

// MARK: - Full Pipeline (Pure Functions)

/// Runs the complete data preparation pipeline.
/// Takes raw posts from any source, returns train/eval split
/// with statistics.
public func prepareTrainingData(
    rawPosts: [RawPost],
    evalRatio: Float = 0.05
) -> TrainingDataResult {
    let cleaned = rawPosts.compactMap { cleanPostForTraining($0) }
    let pairs = cleaned.enumerated().map { index, post in
        formatAsTrainingPair(post, index: index)
    }
    let (train, eval) = splitDataset(pairs, evalRatio: evalRatio)

    let stats = PipelineStats(
        totalRawPosts: rawPosts.count,
        afterCleaning: cleaned.count,
        afterURLFilter: cleaned.count,
        trainCount: train.count,
        evalCount: eval.count
    )

    return TrainingDataResult(
        train: train, eval: eval, stats: stats
    )
}

// MARK: - JSON Decoding Types (Internal)

struct BlueskyExport: Decodable, Sendable {
    let posts: [BlueskyPostEntry]
}

struct BlueskyPostEntry: Decodable, Sendable {
    let text: String
    let createdAt: Date
    let isRepost: Bool?
}

struct TwitterArchive: Decodable, Sendable {
    let tweets: [TwitterTweet]
}

struct TwitterTweet: Decodable, Sendable {
    let fullText: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case fullText = "full_text"
        case createdAt = "created_at"
    }
}
