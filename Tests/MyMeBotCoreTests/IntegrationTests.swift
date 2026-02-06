import Foundation
@testable import MyMeBotCore
import Testing

@Suite("Thinking Tag Stripping Tests")
struct ThinkingTagTests {
    @Test("Strips simple thinking tags")
    func stripsSimple() {
        let input = "<think>I should write something funny</think>Hello!"
        #expect(stripThinkingTags(input) == "Hello!")
    }

    @Test("Strips multiline thinking tags")
    func stripsMultiline() {
        let input = """
        <think>
        Let me think about what to say...
        I'll write about coding.
        </think>
        Just spent 3 hours debugging a typo.
        """
        let result = stripThinkingTags(input)
        #expect(result == "Just spent 3 hours debugging a typo.")
    }

    @Test("Returns text unchanged when no tags")
    func noTags() {
        let input = "Just a normal post with no thinking"
        #expect(stripThinkingTags(input) == input)
    }

    @Test("Handles empty thinking tags")
    func emptyTags() {
        let input = "<think></think>The actual content"
        #expect(stripThinkingTags(input) == "The actual content")
    }
}

@Suite("Generation Request Tests")
struct GenerationRequestTests {
    @Test("Builds request with user profile context")
    func buildsWithProfile() {
        let profile = UserProfile(
            handle: "bobbby.online",
            displayName: "Bobby",
            bio: "Sarcastic developer"
        )
        let request = buildGenerationRequest(
            config: InferenceConfig(),
            userProfile: profile,
            recentPosts: ["Post 1", "Post 2"],
            topic: nil
        )
        #expect(request.prompt.contains("Bobby"))
        #expect(request.prompt.contains("bobbby.online"))
        #expect(request.prompt.contains("Sarcastic developer"))
        #expect(request.prompt.contains("Post 1"))
    }

    @Test("Builds request with topic")
    func buildsWithTopic() {
        let profile = UserProfile(
            handle: "test.bsky.social",
            displayName: "Test",
            bio: "Testing"
        )
        let request = buildGenerationRequest(
            config: InferenceConfig(),
            userProfile: profile,
            recentPosts: [],
            topic: "Swift development"
        )
        #expect(request.prompt.contains("Swift development"))
    }

    @Test("Request preserves config")
    func preservesConfig() {
        let config = InferenceConfig(
            temperature: 0.9,
            maxTokens: 200
        )
        let profile = UserProfile(
            handle: "t", displayName: "T", bio: "b"
        )
        let request = buildGenerationRequest(
            config: config,
            userProfile: profile,
            recentPosts: [],
            topic: nil
        )
        #expect(request.config.temperature == 0.9)
        #expect(request.config.maxTokens == 200)
    }
}

@Suite("AT Protocol Record Tests")
struct ATProtoRecordTests {
    @Test("Builds valid post record")
    func buildsRecord() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let record = buildPostRecord(
            text: "Hello Bluesky!",
            createdAt: date
        )
        #expect(record.text == "Hello Bluesky!")
        #expect(record.type == "app.bsky.feed.post")
        #expect(record.createdAt.contains("2023"))
    }

    @Test("Record has ISO8601 date format")
    func iso8601Format() {
        let record = buildPostRecord(
            text: "Test",
            createdAt: Date()
        )
        #expect(record.createdAt.contains("T"))
        #expect(
            record.createdAt.contains("Z") ||
                record.createdAt.contains("+")
        )
    }
}

@Suite("End-to-End Processing Tests")
struct EndToEndProcessingTests {
    @Test("Processes clean output for review mode")
    func reviewMode() {
        let result = processLLMOutput(
            raw: "A great post about coding",
            settings: PostSettings(autoPostEnabled: false)
        )
        #expect(result.post.text == "A great post about coding")
        #expect(result.post.validation == .valid)
        #expect(result.shouldPost == false)
        #expect(result.record.type == "app.bsky.feed.post")
    }

    @Test("Processes output for auto-post mode")
    func autoPostMode() {
        let result = processLLMOutput(
            raw: "Auto-posting this one",
            settings: PostSettings(
                autoPostEnabled: true,
                requireValidation: true
            )
        )
        #expect(result.shouldPost == true)
    }

    @Test("Strips thinking tags before processing")
    func stripsThinking() {
        let raw = "<think>reasoning here</think>The actual post"
        let result = processLLMOutput(
            raw: raw,
            settings: PostSettings()
        )
        #expect(result.post.text == "The actual post")
    }

    @Test("Preserves long output with tooLong validation")
    func preservesLongOutput() {
        let longText = String(repeating: "word ", count: 100)
        let result = processLLMOutput(
            raw: longText,
            settings: PostSettings()
        )
        #expect(result.post.text.count > BlueskyLimits.maxPostLength)
        #expect(result.post.validation == .tooLong(
            characterCount: result.post.text.count,
            limit: BlueskyLimits.maxPostLength
        ))
    }

    @Test("Rejects empty output for auto-post")
    func rejectsEmptyAutoPost() {
        let result = processLLMOutput(
            raw: "<think>thinking only, no output</think>",
            settings: PostSettings(autoPostEnabled: true)
        )
        #expect(result.shouldPost == false)
    }

    @Test("Full pipeline with mock engine")
    func fullPipelineWithMock() async throws {
        let engine = MockLLMEngine(
            response: "<think>hmm</think>Swift is awesome"
        )
        let raw = try await engine.generate(
            prompt: "test",
            config: InferenceConfig()
        )
        let result = processLLMOutput(
            raw: raw,
            settings: PostSettings(autoPostEnabled: true)
        )
        #expect(result.post.text == "Swift is awesome")
        #expect(result.shouldPost == true)
        #expect(result.record.text == "Swift is awesome")
    }
}
