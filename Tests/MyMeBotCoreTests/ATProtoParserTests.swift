import Foundation
@testable import MyMeBotCore
import Testing

@Suite("Session Response Parser Tests")
struct SessionResponseParserTests {
    @Test("Parses valid session response")
    func parsesValid() throws {
        let json: [String: Any] = [
            "did": "did:plc:abc",
            "handle": "alice.bsky.social",
            "accessJwt": "jwt-token",
            "refreshJwt": "refresh-token"
        ]
        let data = try JSONSerialization.data(
            withJSONObject: json
        )
        let session = try parseSessionResponse(data: data)
        #expect(session.did == "did:plc:abc")
        #expect(session.handle == "alice.bsky.social")
        #expect(session.accessJwt == "jwt-token")
        #expect(session.refreshJwt == "refresh-token")
    }

    @Test("Throws on missing fields")
    func throwsOnMissing() throws {
        let json: [String: Any] = ["did": "did:plc:abc"]
        let data = try JSONSerialization.data(
            withJSONObject: json
        )
        #expect(throws: ATProtoError.self) {
            try parseSessionResponse(data: data)
        }
    }

    @Test("Throws on invalid JSON")
    func throwsOnInvalid() {
        let data = Data("not json".utf8)
        #expect(throws: (any Error).self) {
            try parseSessionResponse(data: data)
        }
    }
}

@Suite("Create Post Response Parser Tests")
struct CreatePostResponseParserTests {
    @Test("Parses valid response")
    func parsesValid() throws {
        let json: [String: Any] = [
            "uri": "at://did:plc:abc/app.bsky.feed.post/123",
            "cid": "bafyrei..."
        ]
        let data = try JSONSerialization.data(
            withJSONObject: json
        )
        let ref = try parseCreatePostResponse(data: data)
        #expect(ref.uri.contains("app.bsky.feed.post"))
        #expect(ref.cid == "bafyrei...")
    }

    @Test("Throws on missing fields")
    func throwsOnMissing() throws {
        let json: [String: Any] = ["uri": "at://test"]
        let data = try JSONSerialization.data(
            withJSONObject: json
        )
        #expect(throws: ATProtoError.self) {
            try parseCreatePostResponse(data: data)
        }
    }
}

@Suite("Fetch Posts Response Parser Tests")
struct FetchPostsResponseParserTests {
    @Test("Parses feed with posts")
    func parsesFeed() throws {
        let json: [String: Any] = [
            "feed": [
                [
                    "post": [
                        "record": [
                            "text": "Hello world",
                            "createdAt": "2026-01-01T00:00:00Z"
                        ]
                    ]
                ],
                [
                    "post": [
                        "record": [
                            "text": "Second post",
                            "createdAt": "2026-01-02T00:00:00Z"
                        ]
                    ]
                ]
            ],
            "cursor": "next-page"
        ]
        let data = try JSONSerialization.data(
            withJSONObject: json
        )
        let page = try parseFetchPostsResponse(data: data)
        #expect(page.posts.count == 2)
        #expect(page.posts[0].text == "Hello world")
        #expect(page.posts[1].text == "Second post")
        #expect(page.cursor == "next-page")
    }

    @Test("Parses feed without cursor")
    func noCursor() throws {
        let json: [String: Any] = [
            "feed": [] as [[String: Any]]
        ]
        let data = try JSONSerialization.data(
            withJSONObject: json
        )
        let page = try parseFetchPostsResponse(data: data)
        #expect(page.posts.isEmpty)
        #expect(page.cursor == nil)
    }

    @Test("Detects reposts via reason field")
    func detectsReposts() throws {
        let json: [String: Any] = [
            "feed": [
                [
                    "post": [
                        "record": [
                            "text": "Reposted content",
                            "createdAt": "2026-01-01T00:00:00Z"
                        ]
                    ],
                    "reason": [
                        "$type":
                            "app.bsky.feed.defs#reasonRepost"
                    ]
                ]
            ]
        ]
        let data = try JSONSerialization.data(
            withJSONObject: json
        )
        let page = try parseFetchPostsResponse(data: data)
        #expect(page.posts[0].isRepost == true)
    }

    @Test("Throws on invalid structure")
    func throwsOnInvalid() {
        let data = Data("{\"wrong\": true}".utf8)
        #expect(throws: ATProtoError.self) {
            try parseFetchPostsResponse(data: data)
        }
    }
}

@Suite("Adapter Path Tests")
struct AdapterPathTests {
    @Test("Builds correct adapter path")
    func correctPath() {
        let dir = URL(fileURLWithPath: "/models/adapters")
        let path = adapterPath(for: "user123", in: dir)
        #expect(
            path.path == "/models/adapters/user123-adapter.gguf"
        )
    }

    @Test("Different users get different paths")
    func differentUsers() {
        let dir = URL(fileURLWithPath: "/adapters")
        let alicePath = adapterPath(for: "alice", in: dir)
        let bobPath = adapterPath(for: "bob", in: dir)
        #expect(alicePath != bobPath)
    }
}

@Suite("AT Protocol Error Tests")
struct ATProtoErrorTests {
    @Test("Auth failed error is equatable")
    func authFailed() {
        let error1 = ATProtoError.authenticationFailed(
            "bad pass"
        )
        let error2 = ATProtoError.authenticationFailed(
            "bad pass"
        )
        #expect(error1 == error2)
    }

    @Test("Request failed carries status code")
    func requestFailed() {
        let error = ATProtoError.requestFailed(statusCode: 401)
        #expect(error == .requestFailed(statusCode: 401))
        #expect(error != .requestFailed(statusCode: 500))
    }
}
