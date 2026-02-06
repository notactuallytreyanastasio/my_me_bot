import Foundation
@testable import MyMeBotCore
import Testing

@Suite("Bluesky Export Parsing Tests")
struct BlueskyExportParsingTests {
    @Test("Parses valid Bluesky export")
    func parsesValidExport() throws {
        let json = Data("""
        {
            "posts": [
                {
                    "text": "Hello from Bluesky!",
                    "createdAt": "2025-01-15T10:30:00Z",
                    "isRepost": false
                },
                {
                    "text": "Another post here",
                    "createdAt": "2025-01-16T14:00:00Z",
                    "isRepost": false
                }
            ]
        }
        """.utf8)

        let posts = try parseBlueskyExport(json: json)
        #expect(posts.count == 2)
        #expect(posts[0].text == "Hello from Bluesky!")
        #expect(posts[1].text == "Another post here")
        #expect(posts[0].isRepost == false)
    }

    @Test("Marks reposts correctly")
    func marksReposts() throws {
        let json = Data("""
        {
            "posts": [
                {
                    "text": "Original post",
                    "createdAt": "2025-01-15T10:30:00Z",
                    "isRepost": true
                }
            ]
        }
        """.utf8)

        let posts = try parseBlueskyExport(json: json)
        #expect(posts[0].isRepost == true)
    }

    @Test("Throws on invalid JSON")
    func throwsOnInvalidJSON() {
        let json = Data("not json".utf8)
        #expect(throws: (any Error).self) {
            try parseBlueskyExport(json: json)
        }
    }
}

@Suite("Twitter Archive Parsing Tests")
struct TwitterArchiveParsingTests {
    @Test("Parses valid Twitter archive")
    func parsesValidArchive() throws {
        let json = Data("""
        {
            "tweets": [
                {
                    "full_text": "Hello from Twitter!",
                    "created_at": "Mon Jan 15 10:30:00 +0000 2025"
                },
                {
                    "full_text": "Another tweet",
                    "created_at": "Tue Jan 16 14:00:00 +0000 2025"
                }
            ]
        }
        """.utf8)

        let posts = try parseTwitterArchive(json: json)
        #expect(posts.count == 2)
        #expect(posts[0].text == "Hello from Twitter!")
        #expect(posts[1].text == "Another tweet")
    }

    @Test("Detects retweets by RT prefix")
    func detectsRetweets() throws {
        let json = Data("""
        {
            "tweets": [
                {
                    "full_text": "RT @someone: Their original tweet",
                    "created_at": "Mon Jan 15 10:30:00 +0000 2025"
                }
            ]
        }
        """.utf8)

        let posts = try parseTwitterArchive(json: json)
        #expect(posts[0].isRepost == true)
    }
}

@Suite("Post Cleaning Tests")
struct PostCleaningTests {
    @Test("Valid post is cleaned")
    func validPost() {
        let post = RawPost(text: "This is a normal post", createdAt: Date())
        let result = cleanPost(post)
        #expect(result != nil)
        #expect(result?.text == "This is a normal post")
    }

    @Test("Reposts are filtered out")
    func repostsFiltered() {
        let post = RawPost(
            text: "RT @someone: their post",
            createdAt: Date(),
            isRepost: true
        )
        #expect(cleanPost(post) == nil)
    }

    @Test("Empty posts are filtered out")
    func emptyFiltered() {
        let post = RawPost(text: "", createdAt: Date())
        #expect(cleanPost(post) == nil)
    }

    @Test("Short posts are filtered out")
    func shortFiltered() {
        let post = RawPost(text: "Hi", createdAt: Date())
        #expect(cleanPost(post) == nil)
    }

    @Test("Whitespace-only posts are filtered out")
    func whitespaceFiltered() {
        let post = RawPost(text: "   \n\t  ", createdAt: Date())
        #expect(cleanPost(post) == nil)
    }

    @Test("Posts are trimmed")
    func trimmed() {
        let post = RawPost(text: "  Hello world!  ", createdAt: Date())
        let result = cleanPost(post)
        #expect(result?.text == "Hello world!")
    }
}

@Suite("Training Pair Formatting Tests")
struct TrainingPairFormattingTests {
    @Test("Formats post as training pair with default prompt")
    func formatsCorrectly() {
        let post = CleanedPost(
            text: "My original post text",
            createdAt: Date()
        )
        let pair = formatAsTrainingPair(post, index: 0)
        #expect(pair.completion == "My original post text")
        #expect(pair.prompt == trainingPrompts[0])
    }

    @Test("Varied prompts cycle through list")
    func variedPrompts() {
        let post = CleanedPost(text: "Test post", createdAt: Date())
        let promptCount = trainingPrompts.count
        for idx in 0 ..< promptCount {
            let pair = formatAsTrainingPair(post, index: idx)
            #expect(pair.prompt == trainingPrompts[idx])
        }
        let wrappedPair = formatAsTrainingPair(post, index: promptCount)
        #expect(wrappedPair.prompt == trainingPrompts[0])
    }
}

@Suite("Dataset Split Tests")
struct DatasetSplitTests {
    @Test("Splits at default 10% eval ratio")
    func defaultSplit() {
        let pairs = (0 ..< 100).map {
            TrainingPair(prompt: "p\($0)", completion: "c\($0)")
        }
        let (train, eval) = splitDataset(pairs)
        #expect(train.count == 90)
        #expect(eval.count == 10)
    }

    @Test("Minimum 1 eval sample")
    func minimumEval() {
        let pairs = [
            TrainingPair(prompt: "p1", completion: "c1"),
            TrainingPair(prompt: "p2", completion: "c2")
        ]
        let (train, eval) = splitDataset(pairs)
        #expect(eval.count >= 1)
        #expect(train.count + eval.count == pairs.count)
    }

    @Test("Custom eval ratio")
    func customRatio() {
        let pairs = (0 ..< 100).map {
            TrainingPair(prompt: "p\($0)", completion: "c\($0)")
        }
        let (train, eval) = splitDataset(pairs, evalRatio: 0.2)
        #expect(train.count == 80)
        #expect(eval.count == 20)
    }

    @Test("Train and eval sets are disjoint")
    func disjoint() {
        let pairs = (0 ..< 50).map {
            TrainingPair(prompt: "p\($0)", completion: "c\($0)")
        }
        let (train, eval) = splitDataset(pairs)
        let trainSet = Set(train.map(\.prompt))
        let evalSet = Set(eval.map(\.prompt))
        #expect(trainSet.isDisjoint(with: evalSet))
    }
}

@Suite("Mock LLM Engine Tests")
struct MockLLMEngineTests {
    @Test("Returns configured response")
    func returnsConfiguredResponse() async throws {
        let engine = MockLLMEngine(response: "Test response")
        let result = try await engine.generate(
            prompt: "Any prompt",
            config: InferenceConfig()
        )
        #expect(result == "Test response")
    }

    @Test("Default response is not empty")
    func defaultResponse() async throws {
        let engine = MockLLMEngine()
        let result = try await engine.generate(
            prompt: "test",
            config: InferenceConfig()
        )
        #expect(!result.isEmpty)
    }
}
