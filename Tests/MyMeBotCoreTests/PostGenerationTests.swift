import Foundation
@testable import MyMeBotCore
import Testing

@Suite("Prompt Formatting Tests")
struct PromptFormattingTests {
    @Test("Prompt includes user context")
    func includesUserContext() {
        let result = formatBlueskyPrompt(
            userContext: "Sarcastic tech commentary",
            recentPosts: [],
            topic: nil
        )
        #expect(result.contains("Sarcastic tech commentary"))
    }

    @Test("Prompt includes recent posts as examples")
    func includesRecentPosts() {
        let posts = ["First post", "Second post"]
        let result = formatBlueskyPrompt(
            userContext: "Test",
            recentPosts: posts,
            topic: nil
        )
        #expect(result.contains("First post"))
        #expect(result.contains("Second post"))
    }

    @Test("Prompt includes topic when provided")
    func includesTopic() {
        let result = formatBlueskyPrompt(
            userContext: "Test",
            recentPosts: [],
            topic: "AI on mobile devices"
        )
        #expect(result.contains("AI on mobile devices"))
    }

    @Test("Prompt omits topic section when nil")
    func omitsTopicWhenNil() {
        let result = formatBlueskyPrompt(
            userContext: "Test",
            recentPosts: [],
            topic: nil
        )
        #expect(!result.contains("Write about:"))
    }

    @Test("Prompt limits recent posts to 5")
    func limitsPosts() {
        let posts = (1 ... 10).map { "Post \($0)" }
        let result = formatBlueskyPrompt(
            userContext: "Test",
            recentPosts: posts,
            topic: nil
        )
        #expect(result.contains("Post 5"))
        #expect(!result.contains("Post 6"))
    }

    @Test("Prompt includes character limit")
    func includesCharLimit() {
        let result = formatBlueskyPrompt(
            userContext: "Test",
            recentPosts: [],
            topic: nil
        )
        #expect(result.contains("300"))
    }
}

@Suite("Post Validation Tests")
struct PostValidationFunctionTests {
    @Test("Valid post passes", arguments: [
        "Hello world",
        "A normal length post about something interesting",
        String(repeating: "a", count: 300)
    ])
    func validPosts(text: String) {
        #expect(validateGeneratedPost(text) == .valid)
    }

    @Test("Empty post fails")
    func emptyPost() {
        #expect(validateGeneratedPost("") == .empty)
    }

    @Test("Whitespace-only post fails")
    func whitespaceOnly() {
        #expect(validateGeneratedPost("   \n\t  ") == .empty)
    }

    @Test("Too long post reports excess")
    func tooLongPost() {
        let longPost = String(repeating: "a", count: 350)
        let result = validateGeneratedPost(longPost)
        #expect(result == .tooLong(characterCount: 350, limit: 300))
    }

    @Test("Custom max length is respected")
    func customMaxLength() {
        let post = String(repeating: "a", count: 50)
        let result = validateGeneratedPost(post, maxLength: 30)
        #expect(result == .tooLong(characterCount: 50, limit: 30))
    }
}

@Suite("Truncation Tests")
struct TruncationTests {
    @Test("Short text is returned unchanged")
    func shortText() {
        #expect(truncateToBlueskyLimit("Hello world") == "Hello world")
    }

    @Test("Text at exact limit is returned unchanged")
    func exactLimit() {
        let text = String(repeating: "a", count: 300)
        #expect(truncateToBlueskyLimit(text) == text)
    }

    @Test("Long text is truncated with ellipsis")
    func longText() {
        let text = String(repeating: "word ", count: 100)
        let result = truncateToBlueskyLimit(text)
        #expect(result.count <= BlueskyLimits.maxPostLength)
        #expect(result.hasSuffix("\u{2026}"))
    }

    @Test("Truncation happens at word boundary")
    func wordBoundary() {
        let text = "This is a test " + String(repeating: "x", count: 300)
        let result = truncateToBlueskyLimit(text)
        #expect(!result.contains("xxxx"))
    }

    @Test("Whitespace is trimmed before truncation")
    func trimsWhitespace() {
        let text = "  Hello world  "
        #expect(truncateToBlueskyLimit(text) == "Hello world")
    }
}

@Suite("Post Processing Composition Tests")
struct PostProcessingCompositionTests {
    @Test("processGeneratedPost preserves long text with tooLong validation")
    func preservesLongText() {
        let longText = String(repeating: "word ", count: 100)
        let result = processGeneratedPost(longText)
        #expect(result.text.count > BlueskyLimits.maxPostLength)
        #expect(result.validation == .tooLong(
            characterCount: result.text.count,
            limit: BlueskyLimits.maxPostLength
        ))
    }

    @Test("processGeneratedPost trims whitespace")
    func trimsWhitespace() {
        let result = processGeneratedPost("  Hello world!  ")
        #expect(result.text == "Hello world!")
        #expect(result.validation == .valid)
    }

    @Test("processGeneratedPost handles empty input")
    func emptyInput() {
        let result = processGeneratedPost("")
        #expect(result.validation == .empty)
    }

    @Test("processGeneratedPost short text passes through")
    func shortText() {
        let result = processGeneratedPost("Just a test post")
        #expect(result.text == "Just a test post")
        #expect(result.validation == .valid)
    }
}

@Suite("Auto-Post Decision Tests")
struct AutoPostDecisionTests {
    let validPost = ProcessedPost(
        text: "A valid post",
        validation: .valid,
        generatedAt: Date()
    )

    let invalidPost = ProcessedPost(
        text: String(repeating: "a", count: 350),
        validation: .tooLong(characterCount: 350, limit: 300),
        generatedAt: Date()
    )

    @Test("Auto-post disabled returns false")
    func disabledAutoPost() {
        let settings = PostSettings(autoPostEnabled: false)
        #expect(shouldAutoPost(validPost, settings: settings) == false)
    }

    @Test("Auto-post enabled with valid post returns true")
    func enabledWithValidPost() {
        let settings = PostSettings(autoPostEnabled: true, requireValidation: true)
        #expect(shouldAutoPost(validPost, settings: settings) == true)
    }

    @Test("Auto-post enabled with invalid post and validation required returns false")
    func enabledWithInvalidPostAndValidation() {
        let settings = PostSettings(autoPostEnabled: true, requireValidation: true)
        #expect(shouldAutoPost(invalidPost, settings: settings) == false)
    }

    @Test("Auto-post enabled with invalid post but no validation returns true")
    func enabledWithInvalidPostNoValidation() {
        let settings = PostSettings(autoPostEnabled: true, requireValidation: false)
        #expect(shouldAutoPost(invalidPost, settings: settings) == true)
    }
}

@Suite("Emoji Stripping Tests")
struct EmojiStrippingTests {
    @Test("Strips emoji from text")
    func stripsEmoji() {
        let result = stripEmoji("Hello world 🌍🔥")
        #expect(!result.contains("🌍"))
        #expect(!result.contains("🔥"))
        #expect(result.contains("Hello world"))
    }

    @Test("Preserves plain text")
    func preservesPlainText() {
        let result = stripEmoji("Just a normal post")
        #expect(result == "Just a normal post")
    }

    @Test("Preserves numbers and punctuation")
    func preservesNumbers() {
        let result = stripEmoji("Test 123! @user #tag")
        #expect(result == "Test 123! @user #tag")
    }
}

@Suite("Hashtag Stripping Tests")
struct HashtagStrippingTests {
    @Test("Strips hashtags from text")
    func stripsHashtags() {
        let result = stripHashtags("Great day #blessed #happy")
        #expect(!result.contains("#blessed"))
        #expect(!result.contains("#happy"))
        #expect(result.contains("Great day"))
    }

    @Test("Preserves text without hashtags")
    func preservesPlainText() {
        let result = stripHashtags("No hashtags here")
        #expect(result == "No hashtags here")
    }

    @Test("Strips mid-sentence hashtags")
    func stripsMidSentence() {
        let result = stripHashtags("This #topic is interesting")
        #expect(result == "This is interesting")
    }
}
