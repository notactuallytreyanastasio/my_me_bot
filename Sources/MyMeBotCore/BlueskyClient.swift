import Foundation

// MARK: - Bluesky Client Protocol

/// Protocol for interacting with the Bluesky AT Protocol API.
/// Real implementation handles network I/O; mock used in tests.
public protocol BlueskyClient: Sendable {
    func fetchPosts(
        handle: String,
        cursor: String?
    ) async throws -> PostsPage

    func createPost(text: String) async throws -> PostRef
}

// MARK: - Mock Client for Testing

/// A mock Bluesky client that returns predetermined responses.
public struct MockBlueskyClient: BlueskyClient {
    private let posts: [RawPost]
    private let postRef: PostRef

    public init(
        posts: [RawPost] = [],
        postRef: PostRef = PostRef(uri: "at://mock/post/1", cid: "mock-cid")
    ) {
        self.posts = posts
        self.postRef = postRef
    }

    public func fetchPosts(
        handle: String,
        cursor: String?
    ) async throws -> PostsPage {
        PostsPage(posts: posts, cursor: nil)
    }

    public func createPost(text: String) async throws -> PostRef {
        postRef
    }
}
