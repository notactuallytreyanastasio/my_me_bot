import Foundation
@testable import MyMeBotCore
import Testing

@Suite("URL Detection Tests")
struct URLDetectionTests {
    @Test("Normal text is not URL-heavy")
    func normalText() {
        #expect(!isURLHeavy("Just a regular post about coding"))
    }

    @Test("Text with small URL is not URL-heavy")
    func smallURL() {
        let text = "Check out this cool thing I made https://example.com"
        #expect(!isURLHeavy(text))
    }

    @Test("Text dominated by URL is URL-heavy")
    func dominatedByURL() {
        let text = "https://example.com/very/long/path/to/some/resource"
        #expect(isURLHeavy(text))
    }

    @Test("Multiple URLs making majority is URL-heavy")
    func multipleURLs() {
        let text = "Links: https://a.com/path https://b.com/path"
        #expect(isURLHeavy(text))
    }

    @Test("Empty text is not URL-heavy")
    func emptyText() {
        #expect(!isURLHeavy(""))
    }
}

@Suite("Enhanced Post Cleaning Tests")
struct EnhancedPostCleaningTests {
    @Test("URL-heavy posts are filtered")
    func urlHeavyFiltered() {
        let post = RawPost(
            text: "https://example.com/very/long/path/to/resource",
            createdAt: Date()
        )
        #expect(cleanPostForTraining(post) == nil)
    }

    @Test("Normal posts pass enhanced cleaning")
    func normalPostPasses() {
        let post = RawPost(
            text: "This is a great post about Swift development",
            createdAt: Date()
        )
        let result = cleanPostForTraining(post)
        #expect(result != nil)
        #expect(
            result?.text == "This is a great post about Swift development"
        )
    }

    @Test("Reposts still filtered in enhanced cleaning")
    func repostsStillFiltered() {
        let post = RawPost(
            text: "RT @someone: their post content here",
            createdAt: Date(),
            isRepost: true
        )
        #expect(cleanPostForTraining(post) == nil)
    }
}

@Suite("ChatML Export Tests")
struct ChatMLExportTests {
    @Test("Training pair converts to ChatML")
    func convertsToChat() {
        let pair = TrainingPair(
            prompt: "Write a tweet.",
            completion: "Hello world!"
        )
        let chatML = toChatML(pair)
        #expect(chatML.messages.count == 2)
        #expect(chatML.messages[0].role == "user")
        #expect(chatML.messages[0].content == "Write a tweet.")
        #expect(chatML.messages[1].role == "assistant")
        #expect(chatML.messages[1].content == "Hello world!")
    }

    @Test("ChatML serializes to valid JSON line")
    func serializesToJSON() throws {
        let example = ChatMLExample(messages: [
            ChatMLMessage(role: "user", content: "Test prompt"),
            ChatMLMessage(role: "assistant", content: "Test response")
        ])
        let line = try chatMLToJSONLine(example)
        #expect(line.contains("\"role\":\"user\""))
        #expect(line.contains("\"role\":\"assistant\""))
        #expect(!line.contains("\n"))
    }

    @Test("JSONL output has one line per pair")
    func jsonlLineCount() throws {
        let pairs = [
            TrainingPair(prompt: "p1", completion: "c1"),
            TrainingPair(prompt: "p2", completion: "c2"),
            TrainingPair(prompt: "p3", completion: "c3")
        ]
        let jsonl = try trainingPairsToJSONL(pairs)
        let lines = jsonl.split(separator: "\n")
        #expect(lines.count == 3)
    }

    @Test("JSONL lines are valid JSON")
    func jsonlLinesAreValidJSON() throws {
        let pairs = [
            TrainingPair(prompt: "p1", completion: "c1")
        ]
        let jsonl = try trainingPairsToJSONL(pairs)
        let data = Data(jsonl.utf8)
        let decoded = try JSONDecoder().decode(
            ChatMLExample.self, from: data
        )
        #expect(decoded.messages.count == 2)
    }
}

@Suite("Training Pipeline Tests")
struct TrainingPipelineTests {
    @Test("Full pipeline produces train and eval sets")
    func fullPipeline() {
        let posts = (0 ..< 100).map { idx in
            RawPost(
                text: "This is post number \(idx) with enough content",
                createdAt: Date()
            )
        }
        let result = prepareTrainingData(rawPosts: posts)
        let train = result.train
        let eval = result.eval
        let stats = result.stats
        #expect(train.count + eval.count == 100)
        #expect(stats.totalRawPosts == 100)
        #expect(stats.trainCount == train.count)
        #expect(stats.evalCount == eval.count)
    }

    @Test("Pipeline filters reposts")
    func filtersReposts() {
        let posts = [
            RawPost(
                text: "Original post with enough characters",
                createdAt: Date()
            ),
            RawPost(
                text: "RT @someone: reposted content here",
                createdAt: Date(),
                isRepost: true
            )
        ]
        let result = prepareTrainingData(rawPosts: posts)
        let train = result.train
        let eval = result.eval
        let stats = result.stats
        #expect(train.count + eval.count == 1)
        #expect(stats.totalRawPosts == 2)
        #expect(stats.afterCleaning == 1)
    }

    @Test("Pipeline uses varied prompts")
    func usesVariedPrompts() {
        let posts = (0 ..< 20).map { idx in
            RawPost(
                text: "Post number \(idx) with sufficient length",
                createdAt: Date()
            )
        }
        let result = prepareTrainingData(rawPosts: posts)
        let allPairs = result.train + result.eval
        let uniquePrompts = Set(allPairs.map(\.prompt))
        #expect(uniquePrompts.count > 1)
    }
}

@Suite("Mock Bluesky Client Tests")
struct MockBlueskyClientTests {
    @Test("Returns configured posts")
    func returnsPosts() async throws {
        let mockPosts = [
            RawPost(text: "Hello Bluesky!", createdAt: Date()),
            RawPost(text: "Another post", createdAt: Date())
        ]
        let client = MockBlueskyClient(posts: mockPosts)
        let page = try await client.fetchPosts(
            handle: "test.bsky.social",
            cursor: nil
        )
        #expect(page.posts.count == 2)
        #expect(page.cursor == nil)
    }

    @Test("Creates post and returns ref")
    func createsPost() async throws {
        let client = MockBlueskyClient()
        let ref = try await client.createPost(text: "Test post")
        #expect(!ref.uri.isEmpty)
        #expect(!ref.cid.isEmpty)
    }
}

@Suite("LoRA Config Tests")
struct LoRAConfigTests {
    @Test("Default config matches proven v5 settings")
    func defaultConfig() {
        let config = LoRAConfig()
        #expect(config.rank == 8)
        #expect(config.scale == 20.0)
        #expect(config.iterations == 25000)
        #expect(config.learningRate == 1e-5)
        #expect(config.batchSize == 1)
        #expect(config.gradAccumulationSteps == 8)
        #expect(config.maxSeqLength == 256)
        #expect(config.seed == 42)
    }

    @Test("Custom config preserves values")
    func customConfig() {
        let config = LoRAConfig(
            modelName: "custom/model",
            rank: 16,
            scale: 32.0,
            iterations: 5000
        )
        #expect(config.modelName == "custom/model")
        #expect(config.rank == 16)
        #expect(config.scale == 32.0)
        #expect(config.iterations == 5000)
    }
}
