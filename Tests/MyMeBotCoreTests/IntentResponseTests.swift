import Foundation
@testable import MyMeBotCore
import Testing

@Suite("Intent Response Builder Tests")
struct IntentResponseBuilderTests {
    let validPost = ProcessedPost(
        text: "A great post",
        validation: .valid,
        generatedAt: Date()
    )

    @Test("Auto-posted with ref marks as auto-posted")
    func autoPosted() {
        let result = GenerationResult(
            post: validPost,
            record: ATProtoRecord(
                text: "A great post",
                createdAt: "2026-01-01T00:00:00Z"
            ),
            shouldPost: true
        )
        let ref = PostRef(
            uri: "at://did:plc:x/post/1", cid: "abc"
        )
        let response = buildIntentResponse(
            result: result, postRef: ref
        )
        #expect(response.wasAutoPosted == true)
        #expect(response.text == "A great post")
        #expect(response.postRef?.uri == ref.uri)
    }

    @Test("Review mode marks as not auto-posted")
    func reviewMode() {
        let result = GenerationResult(
            post: validPost,
            record: ATProtoRecord(
                text: "A great post",
                createdAt: "2026-01-01T00:00:00Z"
            ),
            shouldPost: false
        )
        let response = buildIntentResponse(
            result: result, postRef: nil
        )
        #expect(response.wasAutoPosted == false)
        #expect(response.postRef == nil)
    }

    @Test("Auto-post intent but post failed has no ref")
    func autoPostFailed() {
        let result = GenerationResult(
            post: validPost,
            record: ATProtoRecord(
                text: "A great post",
                createdAt: "2026-01-01T00:00:00Z"
            ),
            shouldPost: true
        )
        let response = buildIntentResponse(
            result: result, postRef: nil
        )
        #expect(response.wasAutoPosted == false)
    }

    @Test("Response preserves validation status")
    func preservesValidation() {
        let invalidPost = ProcessedPost(
            text: String(repeating: "a", count: 350),
            validation: .tooLong(
                characterCount: 350, limit: 300
            ),
            generatedAt: Date()
        )
        let result = GenerationResult(
            post: invalidPost,
            record: ATProtoRecord(
                text: invalidPost.text,
                createdAt: "2026-01-01T00:00:00Z"
            ),
            shouldPost: false
        )
        let response = buildIntentResponse(
            result: result, postRef: nil
        )
        #expect(
            response.validation
                == .tooLong(characterCount: 350, limit: 300)
        )
    }
}

@Suite("Notification Content Tests")
struct NotificationContentTests {
    let validPost = ProcessedPost(
        text: "Just shipped a new feature",
        validation: .valid,
        generatedAt: Date()
    )

    @Test("Review mode notification")
    func reviewNotification() {
        let notification = buildNotification(
            for: validPost, mode: .review
        )
        #expect(notification.title == "New post ready for review")
        #expect(
            notification.body.contains("shipped a new feature")
        )
        #expect(notification.category == "POST_REVIEW")
    }

    @Test("Auto-post mode notification")
    func autoNotification() {
        let notification = buildNotification(
            for: validPost, mode: .auto
        )
        #expect(notification.title == "Post published")
        #expect(
            notification.body.contains("shipped a new feature")
        )
        #expect(notification.category == "POST_PUBLISHED")
    }

    @Test("Long post is truncated in notification body")
    func longPostTruncated() {
        let longPost = ProcessedPost(
            text: String(repeating: "word ", count: 60),
            validation: .valid,
            generatedAt: Date()
        )
        let notification = buildNotification(
            for: longPost, mode: .review
        )
        #expect(notification.body.count <= 100)
    }

    @Test("Error notification has correct category")
    func errorNotification() {
        let notification = buildErrorNotification(
            error: "Model failed to load"
        )
        #expect(
            notification.title == "Post generation failed"
        )
        #expect(
            notification.body == "Model failed to load"
        )
        #expect(notification.category == "POST_ERROR")
    }
}
