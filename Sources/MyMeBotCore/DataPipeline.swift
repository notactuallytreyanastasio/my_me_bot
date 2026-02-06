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

/// Formats a cleaned post as a training pair for LoRA fine-tuning.
/// - Parameter post: Cleaned post
/// - Returns: Training pair with instruction prompt and completion
public func formatAsTrainingPair(_ post: CleanedPost) -> TrainingPair {
    let prompt = "Write a social media post in my style:"
    return TrainingPair(prompt: prompt, completion: post.text)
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
    let evalCount = max(1, Int(Float(pairs.count) * evalRatio))
    let trainCount = pairs.count - evalCount

    let train = Array(pairs.prefix(trainCount))
    let eval = Array(pairs.suffix(evalCount))

    return (train: train, eval: eval)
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
