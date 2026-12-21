import Foundation

public enum S3ClientError: Error, Equatable {
    case invalidURL
    case httpStatus(Int, String)
}

public protocol ObjectUploader: Sendable {
    func put(key: String, data: Data, contentType: String) async throws
}

public protocol ObjectStore: ObjectUploader {
    func get(key: String) async throws -> Data
    func list(prefix: String) async throws -> [String]
}

public final class S3Client: ObjectStore, @unchecked Sendable {
    public let configuration: S3Configuration
    private let session: URLSession

    public init(configuration: S3Configuration, session: URLSession = .shared) {
        self.configuration = configuration
        self.session = session
    }

    public func put(key: String, data: Data, contentType: String) async throws {
        let request = try signedRequest(method: "PUT", key: key, query: "", payload: data, contentType: contentType)
        let (body, response) = try await session.data(for: request)
        try throwIfNeeded(response: response, body: body)
    }

    public func get(key: String) async throws -> Data {
        let request = try signedRequest(method: "GET", key: key, query: "", payload: Data(), contentType: nil)
        let (body, response) = try await session.data(for: request)
        try throwIfNeeded(response: response, body: body)
        return body
    }

    public func list(prefix: String) async throws -> [String] {
        let encodedPrefix = S3Signer.uriEncode(prefix, encodeSlash: true)
        let query = "list-type=2&prefix=\(encodedPrefix)"
        let request = try signedRequest(method: "GET", key: "", query: query, payload: Data(), contentType: nil)
        let (body, response) = try await session.data(for: request)
        try throwIfNeeded(response: response, body: body)
        return Self.parseListKeys(body)
    }

    public func objectURL(key: String) throws -> URL {
        try makeURL(key: key, query: "")
    }

    private func signedRequest(method: String, key: String, query: String, payload: Data, contentType: String?) throws -> URLRequest {
        let url = try makeURL(key: key, query: query)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = method == "PUT" ? payload : nil
        let headers = S3Signer.signedHeaders(
            method: method,
            configuration: configuration,
            key: key,
            query: canonicalQuery(query),
            payload: payload,
            contentType: contentType
        )
        for (name, value) in headers where name != "host" {
            request.setValue(value, forHTTPHeaderField: name)
        }
        if let contentType {
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private func makeURL(key: String, query: String) throws -> URL {
        let path = S3Signer.canonicalURI(bucket: configuration.bucket, key: key, pathStyle: configuration.pathStyle)
        var components = URLComponents()
        components.scheme = configuration.endpoint.scheme ?? "https"
        if configuration.pathStyle {
            components.host = configuration.endpoint.host
            components.port = configuration.endpoint.port
        } else {
            let host = configuration.endpoint.host ?? ""
            components.host = "\(configuration.bucket).\(host)"
            components.port = configuration.endpoint.port
        }
        components.percentEncodedPath = path
        if !query.isEmpty {
            components.percentEncodedQuery = canonicalQuery(query)
        }
        guard let url = components.url else { throw S3ClientError.invalidURL }
        return url
    }

    private func canonicalQuery(_ query: String) -> String {
        if query.isEmpty { return "" }
        let pairs = query.split(separator: "&").map(String.init).sorted()
        return pairs.joined(separator: "&")
    }

    private func throwIfNeeded(response: URLResponse, body: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw S3ClientError.httpStatus(-1, "missing HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = String(data: body, encoding: .utf8) ?? ""
            throw S3ClientError.httpStatus(http.statusCode, message)
        }
    }

    public static func parseListKeys(_ data: Data) -> [String] {
        guard let xml = String(data: data, encoding: .utf8) else { return [] }
        var keys: [String] = []
        var search = xml[...]
        while let start = search.range(of: "<Key>") {
            search = search[start.upperBound...]
            guard let end = search.range(of: "</Key>") else { break }
            keys.append(String(search[..<end.lowerBound]))
            search = search[end.upperBound...]
        }
        return keys
    }
}
