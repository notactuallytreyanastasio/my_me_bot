import Foundation
@testable import MyMeBotCore
import Testing

@Suite("Schedule Config Tests")
struct ScheduleConfigTests {
    @Test("Default config has reasonable values")
    func defaultValues() {
        let config = ScheduleConfig()
        #expect(config.postsPerDay == 3)
        #expect(config.earliestHour == 9)
        #expect(config.latestHour == 22)
        #expect(config.minimumIntervalMinutes == 120)
        #expect(config.jitterMinutes == 30)
    }

    @Test("Custom config preserves values")
    func customValues() {
        let config = ScheduleConfig(
            postsPerDay: 5,
            earliestHour: 8,
            latestHour: 20,
            minimumIntervalMinutes: 60,
            jitterMinutes: 15
        )
        #expect(config.postsPerDay == 5)
        #expect(config.earliestHour == 8)
        #expect(config.latestHour == 20)
    }
}

@Suite("Posting Window Tests")
struct PostingWindowTests {
    let config = ScheduleConfig(
        earliestHour: 9, latestHour: 22
    )

    @Test("Time within window returns true")
    func withinWindow() {
        let calendar = Calendar.current
        let noon = calendar.date(
            bySettingHour: 12, minute: 0, second: 0,
            of: Date()
        )
        let result = isWithinPostingWindow(
            date: noon ?? Date(),
            config: config,
            calendar: calendar
        )
        #expect(result == true)
    }

    @Test("Time before window returns false")
    func beforeWindow() {
        let calendar = Calendar.current
        let early = calendar.date(
            bySettingHour: 6, minute: 0, second: 0,
            of: Date()
        )
        let result = isWithinPostingWindow(
            date: early ?? Date(),
            config: config,
            calendar: calendar
        )
        #expect(result == false)
    }

    @Test("Time after window returns false")
    func afterWindow() {
        let calendar = Calendar.current
        let late = calendar.date(
            bySettingHour: 23, minute: 0, second: 0,
            of: Date()
        )
        let result = isWithinPostingWindow(
            date: late ?? Date(),
            config: config,
            calendar: calendar
        )
        #expect(result == false)
    }

    @Test("Exact start of window returns true")
    func exactStart() {
        let calendar = Calendar.current
        let start = calendar.date(
            bySettingHour: 9, minute: 0, second: 0,
            of: Date()
        )
        let result = isWithinPostingWindow(
            date: start ?? Date(),
            config: config,
            calendar: calendar
        )
        #expect(result == true)
    }

    @Test("Exact end of window returns false")
    func exactEnd() {
        let calendar = Calendar.current
        let end = calendar.date(
            bySettingHour: 22, minute: 0, second: 0,
            of: Date()
        )
        let result = isWithinPostingWindow(
            date: end ?? Date(),
            config: config,
            calendar: calendar
        )
        #expect(result == false)
    }
}

@Suite("Minimum Interval Tests")
struct MinimumIntervalTests {
    let config = ScheduleConfig(minimumIntervalMinutes: 120)

    @Test("No previous post allows generation")
    func noPreviousPost() {
        let result = hasMinimumInterval(
            since: nil, now: Date(), config: config
        )
        #expect(result == true)
    }

    @Test("Recent post blocks generation")
    func recentPost() {
        let now = Date()
        let recent = now.addingTimeInterval(-60 * 60)
        let result = hasMinimumInterval(
            since: recent, now: now, config: config
        )
        #expect(result == false)
    }

    @Test("Old enough post allows generation")
    func oldEnoughPost() {
        let now = Date()
        let old = now.addingTimeInterval(-3 * 60 * 60)
        let result = hasMinimumInterval(
            since: old, now: now, config: config
        )
        #expect(result == true)
    }

    @Test("Exact interval boundary allows generation")
    func exactBoundary() {
        let now = Date()
        let exact = now.addingTimeInterval(-120 * 60)
        let result = hasMinimumInterval(
            since: exact, now: now, config: config
        )
        #expect(result == true)
    }
}

@Suite("Daily Limit Tests")
struct DailyLimitTests {
    let config = ScheduleConfig(postsPerDay: 3)

    @Test("Under limit allows posting")
    func underLimit() {
        #expect(
            isUnderDailyLimit(postsToday: 0, config: config)
        )
        #expect(
            isUnderDailyLimit(postsToday: 2, config: config)
        )
    }

    @Test("At limit blocks posting")
    func atLimit() {
        #expect(
            !isUnderDailyLimit(postsToday: 3, config: config)
        )
    }

    @Test("Over limit blocks posting")
    func overLimit() {
        #expect(
            !isUnderDailyLimit(postsToday: 5, config: config)
        )
    }
}

@Suite("Should Generate Now Tests")
struct ShouldGenerateNowTests {
    let config = ScheduleConfig(
        postsPerDay: 3,
        earliestHour: 9,
        latestHour: 22,
        minimumIntervalMinutes: 120
    )

    @Test("All conditions met returns true")
    func allConditionsMet() {
        let calendar = Calendar.current
        let noon = calendar.date(
            bySettingHour: 12, minute: 0, second: 0,
            of: Date()
        ) ?? Date()
        let oldPost = noon.addingTimeInterval(-3 * 60 * 60)

        let result = shouldGenerateNow(
            date: noon,
            lastPostDate: oldPost,
            postsToday: 1,
            config: config,
            calendar: calendar
        )
        #expect(result == true)
    }

    @Test("Outside window returns false")
    func outsideWindow() {
        let calendar = Calendar.current
        let early = calendar.date(
            bySettingHour: 5, minute: 0, second: 0,
            of: Date()
        ) ?? Date()

        let result = shouldGenerateNow(
            date: early,
            lastPostDate: nil,
            postsToday: 0,
            config: config,
            calendar: calendar
        )
        #expect(result == false)
    }

    @Test("Too recent returns false")
    func tooRecent() {
        let calendar = Calendar.current
        let noon = calendar.date(
            bySettingHour: 12, minute: 0, second: 0,
            of: Date()
        ) ?? Date()
        let recent = noon.addingTimeInterval(-30 * 60)

        let result = shouldGenerateNow(
            date: noon,
            lastPostDate: recent,
            postsToday: 0,
            config: config,
            calendar: calendar
        )
        #expect(result == false)
    }

    @Test("Daily limit reached returns false")
    func dailyLimitReached() {
        let calendar = Calendar.current
        let noon = calendar.date(
            bySettingHour: 12, minute: 0, second: 0,
            of: Date()
        ) ?? Date()

        let result = shouldGenerateNow(
            date: noon,
            lastPostDate: nil,
            postsToday: 3,
            config: config,
            calendar: calendar
        )
        #expect(result == false)
    }
}

@Suite("Next Post Time Tests")
struct NextPostTimeTests {
    let config = ScheduleConfig(
        earliestHour: 9,
        latestHour: 22,
        minimumIntervalMinutes: 120
    )

    @Test("Returns time after minimum interval")
    func afterInterval() {
        let calendar = Calendar.current
        let noon = calendar.date(
            bySettingHour: 12, minute: 0, second: 0,
            of: Date()
        ) ?? Date()
        let next = nextPostTime(
            after: noon, config: config, calendar: calendar
        )
        #expect(next != nil)
        let interval = next?.timeIntervalSince(noon) ?? 0
        #expect(interval >= 120 * 60)
    }

    @Test("Returns nil when past end of window")
    func pastWindow() {
        let calendar = Calendar.current
        let late = calendar.date(
            bySettingHour: 23, minute: 0, second: 0,
            of: Date()
        ) ?? Date()
        let next = nextPostTime(
            after: late, config: config, calendar: calendar
        )
        #expect(next == nil)
    }

    @Test("Returns nil when next would be past window")
    func nextWouldBePast() {
        let calendar = Calendar.current
        let nearEnd = calendar.date(
            bySettingHour: 21, minute: 0, second: 0,
            of: Date()
        ) ?? Date()
        let next = nextPostTime(
            after: nearEnd, config: config, calendar: calendar
        )
        #expect(next == nil)
    }
}
