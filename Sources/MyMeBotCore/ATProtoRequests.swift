import Foundation

// MARK: - AT Protocol Endpoints

/// AT Protocol API endpoint paths.
public enum ATProtoEndpoint {
    public static let createSession =
        "/xrpc/com.atproto.server.createSession"
    public static let createRecord =
        "/xrpc/com.atproto.repo.createRecord"
    public static let getAuthorFeed =
        "/xrpc/app.bsky.feed.getAuthorFeed"
}

/// Default Bluesky PDS URL.
public let defaultPDSURL = URL(string: "https://bsky.social")! // swiftlint:disable:this force_unwrapping

// MARK: - Request Builders (Pure Functions)

/// Builds a URLRequest for creating an AT Protocol session.
public func buildCreateSessionRequest(
    credentials: ATProtoCredentials,
    pdsURL: URL = defaultPDSURL
) -> URLRequest {
    let url = pdsURL.appendingPathComponent(
        ATProtoEndpoint.createSession
    )
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue(
        "application/json",
        forHTTPHeaderField: "Content-Type"
    )

    let body: [String: String] = [
        "identifier": credentials.identifier,
        "password": credentials.password
    ]
    request.httpBody = try? JSONEncoder().encode(body)

    return request
}

/// Builds a URLRequest for creating a post on Bluesky.
public func buildCreatePostRequest(
    session: ATProtoSession,
    record: ATProtoRecord,
    pdsURL: URL = defaultPDSURL
) -> URLRequest {
    let url = pdsURL.appendingPathComponent(
        ATProtoEndpoint.createRecord
    )
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue(
        "application/json",
        forHTTPHeaderField: "Content-Type"
    )
    request.setValue(
        "Bearer \(session.accessJwt)",
        forHTTPHeaderField: "Authorization"
    )

    let body: [String: Any] = [
        "repo": session.did,
        "collection": "app.bsky.feed.post",
        "record": [
            "$type": record.type,
            "text": record.text,
            "createdAt": record.createdAt
        ]
    ]
    request.httpBody = try? JSONSerialization.data(
        withJSONObject: body
    )

    return request
}

/// Builds a URLRequest for fetching a user's posts.
public func buildFetchPostsRequest(
    session: ATProtoSession,
    handle: String,
    cursor: String?,
    limit: Int = 50,
    pdsURL: URL = defaultPDSURL
) -> URLRequest {
    let endpointURL = pdsURL.appendingPathComponent(
        ATProtoEndpoint.getAuthorFeed
    )
    var components = URLComponents(
        url: endpointURL,
        resolvingAgainstBaseURL: false
    )
    var queryItems = [
        URLQueryItem(name: "actor", value: handle),
        URLQueryItem(name: "limit", value: String(limit))
    ]
    if let cursor {
        queryItems.append(
            URLQueryItem(name: "cursor", value: cursor)
        )
    }
    components?.queryItems = queryItems

    let finalURL = components?.url ?? endpointURL
    var request = URLRequest(url: finalURL)
    request.httpMethod = "GET"
    request.setValue(
        "Bearer \(session.accessJwt)",
        forHTTPHeaderField: "Authorization"
    )

    return request
}

// MARK: - Response Parsers (Pure Functions)

/// Parses a createSession response into an ATProtoSession.
public func parseSessionResponse(
    data: Data
) throws -> ATProtoSession {
    let json = try JSONSerialization.jsonObject(
        with: data
    ) as? [String: Any]
    guard let json,
          let did = json["did"] as? String,
          let handle = json["handle"] as? String,
          let accessJwt = json["accessJwt"] as? String,
          let refreshJwt = json["refreshJwt"] as? String
    else {
        throw ATProtoError.invalidResponse
    }
    return ATProtoSession(
        did: did,
        handle: handle,
        accessJwt: accessJwt,
        refreshJwt: refreshJwt
    )
}

/// Parses a createRecord response into a PostRef.
public func parseCreatePostResponse(
    data: Data
) throws -> PostRef {
    let json = try JSONSerialization.jsonObject(
        with: data
    ) as? [String: Any]
    guard let json,
          let uri = json["uri"] as? String,
          let cid = json["cid"] as? String
    else {
        throw ATProtoError.invalidResponse
    }
    return PostRef(uri: uri, cid: cid)
}

/// Parses a getAuthorFeed response into a PostsPage.
public func parseFetchPostsResponse(
    data: Data
) throws -> PostsPage {
    let json = try JSONSerialization.jsonObject(
        with: data
    ) as? [String: Any]
    guard let json,
          let feed = json["feed"] as? [[String: Any]]
    else {
        throw ATProtoError.invalidResponse
    }

    let cursor = json["cursor"] as? String
    let posts = feed.compactMap { item -> RawPost? in
        guard let post = item["post"] as? [String: Any],
              let record = post["record"] as? [String: Any],
              let text = record["text"] as? String,
              let createdAt = record["createdAt"] as? String
        else {
            return nil
        }
        let formatter = ISO8601DateFormatter()
        let date = formatter.date(
            from: createdAt
        ) ?? Date()
        let isRepost = item["reason"] != nil
        return RawPost(
            text: text,
            createdAt: date,
            isRepost: isRepost
        )
    }

    return PostsPage(posts: posts, cursor: cursor)
}
