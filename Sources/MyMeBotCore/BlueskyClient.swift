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

// MARK: - Real AT Protocol Client (Imperative Shell)

/// Real Bluesky client that communicates with a PDS via AT Protocol.
/// This is the side-effect boundary — pure request builders and
/// response parsers live in ATProtoRequests.swift.
public final class ATProtoBlueskyClient: BlueskyClient, @unchecked Sendable {
    private let session: ATProtoSession
    private let pdsURL: URL
    private let urlSession: URLSession

    public init(
        session: ATProtoSession,
        pdsURL: URL = defaultPDSURL,
        urlSession: URLSession = .shared
    ) {
        self.session = session
        self.pdsURL = pdsURL
        self.urlSession = urlSession
    }

    /// Authenticates with a PDS and returns a configured client.
    public static func login(
        credentials: ATProtoCredentials,
        pdsURL: URL = defaultPDSURL,
        urlSession: URLSession = .shared
    ) async throws -> ATProtoBlueskyClient {
        let request = buildCreateSessionRequest(
            credentials: credentials,
            pdsURL: pdsURL
        )
        let (data, response) = try await urlSession.data(
            for: request
        )
        guard let http = response as? HTTPURLResponse else {
            throw ATProtoError.invalidResponse
        }
        guard http.statusCode == 200 else {
            let message = String(data: data, encoding: .utf8)
                ?? "Unknown error"
            throw ATProtoError.authenticationFailed(message)
        }
        let session = try parseSessionResponse(data: data)
        return ATProtoBlueskyClient(
            session: session,
            pdsURL: pdsURL,
            urlSession: urlSession
        )
    }

    public func fetchPosts(
        handle: String,
        cursor: String?
    ) async throws -> PostsPage {
        let request = buildFetchPostsRequest(
            session: session,
            handle: handle,
            cursor: cursor,
            pdsURL: pdsURL
        )
        let (data, response) = try await urlSession.data(
            for: request
        )
        guard let http = response as? HTTPURLResponse else {
            throw ATProtoError.invalidResponse
        }
        guard http.statusCode == 200 else {
            throw ATProtoError.requestFailed(
                statusCode: http.statusCode
            )
        }
        return try parseFetchPostsResponse(data: data)
    }

    public func createPost(
        text: String
    ) async throws -> PostRef {
        let record = buildPostRecord(
            text: text,
            createdAt: Date()
        )
        let request = buildCreatePostRequest(
            session: session,
            record: record,
            pdsURL: pdsURL
        )
        let (data, response) = try await urlSession.data(
            for: request
        )
        guard let http = response as? HTTPURLResponse else {
            throw ATProtoError.invalidResponse
        }
        guard http.statusCode == 200 else {
            throw ATProtoError.requestFailed(
                statusCode: http.statusCode
            )
        }
        return try parseCreatePostResponse(data: data)
    }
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
