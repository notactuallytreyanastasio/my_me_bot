import Foundation
@testable import MyMeBotCore
import Testing

@Suite("AT Protocol Credentials Tests")
struct ATProtoCredentialsTests {
    @Test("Credentials store identifier and password")
    func storesValues() {
        let creds = ATProtoCredentials(
            identifier: "test.bsky.social",
            password: "app-pass-1234"
        )
        #expect(creds.identifier == "test.bsky.social")
        #expect(creds.password == "app-pass-1234")
    }

    @Test("Credentials are equatable")
    func equatable() {
        let cred1 = ATProtoCredentials(
            identifier: "user", password: "pass"
        )
        let cred2 = ATProtoCredentials(
            identifier: "user", password: "pass"
        )
        #expect(cred1 == cred2)
    }
}

@Suite("AT Protocol Session Tests")
struct ATProtoSessionTests {
    @Test("Session stores all fields")
    func storesFields() {
        let session = ATProtoSession(
            did: "did:plc:abc123",
            handle: "test.bsky.social",
            accessJwt: "eyJ...",
            refreshJwt: "eyR..."
        )
        #expect(session.did == "did:plc:abc123")
        #expect(session.handle == "test.bsky.social")
        #expect(session.accessJwt == "eyJ...")
        #expect(session.refreshJwt == "eyR...")
    }
}

@Suite("Create Session Request Tests")
struct CreateSessionRequestTests {
    @Test("Request has correct URL")
    func correctURL() {
        let creds = ATProtoCredentials(
            identifier: "test.bsky.social",
            password: "pass"
        )
        let request = buildCreateSessionRequest(
            credentials: creds
        )
        #expect(
            request.url?.absoluteString.contains(
                "com.atproto.server.createSession"
            ) == true
        )
    }

    @Test("Request uses POST method")
    func postMethod() {
        let creds = ATProtoCredentials(
            identifier: "test", password: "pass"
        )
        let request = buildCreateSessionRequest(
            credentials: creds
        )
        #expect(request.httpMethod == "POST")
    }

    @Test("Request has JSON content type")
    func contentType() {
        let creds = ATProtoCredentials(
            identifier: "test", password: "pass"
        )
        let request = buildCreateSessionRequest(
            credentials: creds
        )
        #expect(
            request.value(forHTTPHeaderField: "Content-Type")
                == "application/json"
        )
    }

    @Test("Request body contains credentials")
    func bodyContainsCreds() throws {
        let creds = ATProtoCredentials(
            identifier: "alice.bsky.social",
            password: "secret123"
        )
        let request = buildCreateSessionRequest(
            credentials: creds
        )
        let body = try #require(request.httpBody)
        let json = try JSONSerialization.jsonObject(
            with: body
        ) as? [String: String]
        #expect(json?["identifier"] == "alice.bsky.social")
        #expect(json?["password"] == "secret123")
    }

    @Test("Custom PDS URL is used")
    func customPDS() throws {
        let creds = ATProtoCredentials(
            identifier: "test", password: "pass"
        )
        let pds = try #require(
            URL(string: "https://my-pds.example.com")
        )
        let request = buildCreateSessionRequest(
            credentials: creds,
            pdsURL: pds
        )
        #expect(
            request.url?.host == "my-pds.example.com"
        )
    }
}

@Suite("Create Post Request Tests")
struct CreatePostRequestTests {
    let session = ATProtoSession(
        did: "did:plc:abc",
        handle: "test.bsky.social",
        accessJwt: "test-jwt",
        refreshJwt: "test-refresh"
    )

    @Test("Request has authorization header")
    func authHeader() {
        let record = ATProtoRecord(
            text: "Hello", createdAt: "2026-01-01T00:00:00Z"
        )
        let request = buildCreatePostRequest(
            session: session, record: record
        )
        #expect(
            request.value(forHTTPHeaderField: "Authorization")
                == "Bearer test-jwt"
        )
    }

    @Test("Request body contains post text")
    func bodyContainsText() throws {
        let record = ATProtoRecord(
            text: "Test post",
            createdAt: "2026-01-01T00:00:00Z"
        )
        let request = buildCreatePostRequest(
            session: session, record: record
        )
        let body = try #require(request.httpBody)
        let json = try JSONSerialization.jsonObject(
            with: body
        ) as? [String: Any]
        let inner = json?["record"] as? [String: Any]
        #expect(inner?["text"] as? String == "Test post")
    }

    @Test("Request targets correct endpoint")
    func correctEndpoint() {
        let record = ATProtoRecord(
            text: "Hi", createdAt: "2026-01-01T00:00:00Z"
        )
        let request = buildCreatePostRequest(
            session: session, record: record
        )
        #expect(
            request.url?.absoluteString.contains(
                "com.atproto.repo.createRecord"
            ) == true
        )
    }

    @Test("Request body includes DID as repo")
    func includesDID() throws {
        let record = ATProtoRecord(
            text: "Hi", createdAt: "2026-01-01T00:00:00Z"
        )
        let request = buildCreatePostRequest(
            session: session, record: record
        )
        let body = try #require(request.httpBody)
        let json = try JSONSerialization.jsonObject(
            with: body
        ) as? [String: Any]
        #expect(json?["repo"] as? String == "did:plc:abc")
    }
}

@Suite("Fetch Posts Request Tests")
struct FetchPostsRequestTests {
    let session = ATProtoSession(
        did: "did:plc:abc",
        handle: "test.bsky.social",
        accessJwt: "test-jwt",
        refreshJwt: "test-refresh"
    )

    @Test("Request includes actor parameter")
    func actorParam() {
        let request = buildFetchPostsRequest(
            session: session,
            handle: "alice.bsky.social",
            cursor: nil
        )
        #expect(
            request.url?.absoluteString.contains(
                "actor=alice.bsky.social"
            ) == true
        )
    }

    @Test("Request includes cursor when provided")
    func cursorParam() {
        let request = buildFetchPostsRequest(
            session: session,
            handle: "test",
            cursor: "abc123"
        )
        #expect(
            request.url?.absoluteString.contains(
                "cursor=abc123"
            ) == true
        )
    }

    @Test("Request omits cursor when nil")
    func noCursor() {
        let request = buildFetchPostsRequest(
            session: session,
            handle: "test",
            cursor: nil
        )
        #expect(
            request.url?.absoluteString.contains("cursor")
                == false
        )
    }

    @Test("Request uses GET method")
    func getMethod() {
        let request = buildFetchPostsRequest(
            session: session,
            handle: "test",
            cursor: nil
        )
        #expect(request.httpMethod == "GET")
    }

    @Test("Request has auth header")
    func authHeader() {
        let request = buildFetchPostsRequest(
            session: session,
            handle: "test",
            cursor: nil
        )
        #expect(
            request.value(forHTTPHeaderField: "Authorization")
                == "Bearer test-jwt"
        )
    }
}
