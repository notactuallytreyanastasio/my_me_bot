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

    @Test("Pipeline uses consistent prompt")
    func usesConsistentPrompt() {
        let posts = (0 ..< 20).map { idx in
            RawPost(
                text: "Post number \(idx) with sufficient length",
                createdAt: Date()
            )
        }
        let result = prepareTrainingData(rawPosts: posts)
        let allPairs = result.train + result.eval
        let uniquePrompts = Set(allPairs.map(\.prompt))
        #expect(uniquePrompts.count == 1)
        #expect(allPairs[0].prompt.contains("authentic voice"))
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

@Suite("Prompt Selection Tests")
struct PromptSelectionTests {
    @Test("Index 0 returns first prompt")
    func firstPrompt() {
        #expect(selectTrainingPrompt(index: 0) == trainingPrompts[0])
    }

    @Test("Wraps around at list boundary")
    func wrapsAround() {
        let count = trainingPrompts.count
        #expect(selectTrainingPrompt(index: count) == trainingPrompts[0])
        #expect(
            selectTrainingPrompt(index: count + 1)
                == trainingPrompts[1 % count]
        )
    }

    @Test("Large index wraps correctly")
    func largeIndex() {
        let result = selectTrainingPrompt(index: 1000)
        #expect(trainingPrompts.contains(result))
    }
}

@Suite("Data Pipeline Composition Tests")
struct DataPipelineCompositionTests {
    @Test("Full chain: raw posts to ChatML JSONL")
    func fullChainToJSONL() throws {
        let posts = [
            RawPost(
                text: "This is my authentic voice post",
                createdAt: Date()
            ),
            RawPost(
                text: "Another original thought here",
                createdAt: Date()
            )
        ]
        let result = prepareTrainingData(rawPosts: posts)
        let jsonl = try trainingPairsToJSONL(result.train + result.eval)
        let lines = jsonl.split(separator: "\n")
        #expect(lines.count == 2)

        let decoded = try JSONDecoder().decode(
            ChatMLExample.self, from: Data(lines[0].utf8)
        )
        #expect(decoded.messages[0].role == "user")
        #expect(decoded.messages[1].role == "assistant")
    }

    @Test("All posts filtered returns empty result")
    func allFiltered() {
        let posts = [
            RawPost(text: "Hi", createdAt: Date()),
            RawPost(
                text: "RT @x: repost",
                createdAt: Date(),
                isRepost: true
            ),
            RawPost(
                text: "https://example.com/very/long/url/path/here",
                createdAt: Date()
            )
        ]
        let result = prepareTrainingData(rawPosts: posts)
        #expect(result.train.isEmpty)
        #expect(result.stats.totalRawPosts == 3)
        #expect(result.stats.afterCleaning == 0)
    }

    @Test("JSONL with empty pairs produces empty string")
    func emptyJSONL() throws {
        let jsonl = try trainingPairsToJSONL([])
        #expect(jsonl.isEmpty)
    }

    @Test("JSONL handles special characters in text")
    func specialChars() throws {
        let pairs = [
            TrainingPair(
                prompt: "Write.",
                completion: "Quote: \"hello\" & newline\nhere"
            )
        ]
        let jsonl = try trainingPairsToJSONL(pairs)
        let decoded = try JSONDecoder().decode(
            ChatMLExample.self, from: Data(jsonl.utf8)
        )
        #expect(decoded.messages[1].content.contains("\"hello\""))
        #expect(decoded.messages[1].content.contains("\n"))
    }

    @Test("Consistent prompt in JSONL output")
    func consistentPromptInJSONL() throws {
        let posts = (0 ..< 20).map { idx in
            RawPost(
                text: "Post number \(idx) with enough content here",
                createdAt: Date()
            )
        }
        let result = prepareTrainingData(rawPosts: posts)
        let allPairs = result.train + result.eval
        let jsonl = try trainingPairsToJSONL(allPairs)
        let lines = jsonl.split(separator: "\n")
        let prompts = try lines.map { line -> String in
            let example = try JSONDecoder().decode(
                ChatMLExample.self, from: Data(line.utf8)
            )
            return example.messages[0].content
        }
        let unique = Set(prompts)
        #expect(unique.count == 1)
        #expect(prompts[0].contains("authentic voice"))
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
