import Foundation

// MARK: - Schedule Configuration

/// Configuration for automated post scheduling.
public struct ScheduleConfig: Equatable, Sendable {
    public let postsPerDay: Int
    public let earliestHour: Int
    public let latestHour: Int
    public let minimumIntervalMinutes: Int
    public let jitterMinutes: Int

    public init(
        postsPerDay: Int = 3,
        earliestHour: Int = 9,
        latestHour: Int = 22,
        minimumIntervalMinutes: Int = 120,
        jitterMinutes: Int = 30
    ) {
        self.postsPerDay = postsPerDay
        self.earliestHour = earliestHour
        self.latestHour = latestHour
        self.minimumIntervalMinutes = minimumIntervalMinutes
        self.jitterMinutes = jitterMinutes
    }
}

// MARK: - Schedule Evaluation (Pure Functions)

/// Determines whether the current time falls within the posting window.
public func isWithinPostingWindow(
    date: Date,
    config: ScheduleConfig,
    calendar: Calendar = .current
) -> Bool {
    let hour = calendar.component(.hour, from: date)
    return hour >= config.earliestHour
        && hour < config.latestHour
}

/// Checks whether enough time has passed since the last post.
public func hasMinimumInterval(
    since lastPost: Date?,
    now: Date,
    config: ScheduleConfig
) -> Bool {
    guard let lastPost else { return true }
    let elapsed = now.timeIntervalSince(lastPost)
    let required = Double(config.minimumIntervalMinutes) * 60
    return elapsed >= required
}

/// Checks whether the daily post limit has been reached.
public func isUnderDailyLimit(
    postsToday: Int,
    config: ScheduleConfig
) -> Bool {
    postsToday < config.postsPerDay
}

/// Determines whether a post should be generated right now.
/// Combines all scheduling constraints.
public func shouldGenerateNow(
    date: Date,
    lastPostDate: Date?,
    postsToday: Int,
    config: ScheduleConfig,
    calendar: Calendar = .current
) -> Bool {
    isWithinPostingWindow(
        date: date, config: config, calendar: calendar
    )
        && hasMinimumInterval(
            since: lastPostDate, now: date, config: config
        )
        && isUnderDailyLimit(
            postsToday: postsToday, config: config
        )
}

/// Calculates the next suggested post time.
/// Returns nil if no more posts should be made today.
public func nextPostTime(
    after date: Date,
    config: ScheduleConfig,
    calendar: Calendar = .current
) -> Date? {
    let hour = calendar.component(.hour, from: date)

    if hour >= config.latestHour {
        return nil
    }

    let intervalSeconds = TimeInterval(
        config.minimumIntervalMinutes * 60
    )
    let candidate = date.addingTimeInterval(intervalSeconds)
    let candidateHour = calendar.component(
        .hour, from: candidate
    )

    if candidateHour >= config.latestHour {
        return nil
    }

    if candidateHour < config.earliestHour {
        return calendar.date(
            bySettingHour: config.earliestHour,
            minute: 0,
            second: 0,
            of: candidate
        )
    }

    return candidate
}

// MARK: - Intent Response (Pure Functions)

/// Result of executing a generate-post intent.
public struct IntentResponse: Equatable, Sendable {
    public let text: String
    public let wasAutoPosted: Bool
    public let validation: PostValidation
    public let postRef: PostRef?

    public init(
        text: String,
        wasAutoPosted: Bool,
        validation: PostValidation,
        postRef: PostRef?
    ) {
        self.text = text
        self.wasAutoPosted = wasAutoPosted
        self.validation = validation
        self.postRef = postRef
    }
}

/// Builds an intent response from a generation result.
public func buildIntentResponse(
    result: GenerationResult,
    postRef: PostRef?
) -> IntentResponse {
    IntentResponse(
        text: result.post.text,
        wasAutoPosted: result.shouldPost && postRef != nil,
        validation: result.post.validation,
        postRef: postRef
    )
}

// MARK: - Notification Content (Pure Functions)

/// Content for a local notification about a generated post.
public struct NotificationContent: Equatable, Sendable {
    public let title: String
    public let body: String
    public let category: String

    public init(title: String, body: String, category: String) {
        self.title = title
        self.body = body
        self.category = category
    }
}

/// Builds notification content for a generated post.
public func buildNotification(
    for post: ProcessedPost,
    mode: PostMode
) -> NotificationContent {
    switch mode {
    case .review:
        let preview = String(post.text.prefix(100))
        return NotificationContent(
            title: "New post ready for review",
            body: preview,
            category: "POST_REVIEW"
        )
    case .auto:
        return NotificationContent(
            title: "Post published",
            body: String(post.text.prefix(100)),
            category: "POST_PUBLISHED"
        )
    }
}

/// Builds notification content for a scheduling error.
public func buildErrorNotification(
    error: String
) -> NotificationContent {
    NotificationContent(
        title: "Post generation failed",
        body: error,
        category: "POST_ERROR"
    )
}
