import CryptoKit
import Foundation

public struct S3Configuration: Equatable, Sendable {
    public var endpoint: URL
    public var region: String
    public var bucket: String
    public var accessKey: String
    public var secretKey: String
    public var pathStyle: Bool

    public init(endpoint: URL, region: String, bucket: String, accessKey: String, secretKey: String, pathStyle: Bool) {
        self.endpoint = endpoint
        self.region = region
        self.bucket = bucket
        self.accessKey = accessKey
        self.secretKey = secretKey
        self.pathStyle = pathStyle
    }
}

public enum S3Signer {
    public static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public static func hmacSHA256(key: Data, message: String) -> Data {
        let mac = HMAC<SHA256>.authenticationCode(for: Data(message.utf8), using: SymmetricKey(data: key))
        return Data(mac)
    }

    public static func signingKey(secret: String, dateStamp: String, region: String, service: String = "s3") -> Data {
        let kDate = hmacSHA256(key: Data("AWS4\(secret)".utf8), message: dateStamp)
        let kRegion = hmacSHA256(key: kDate, message: region)
        let kService = hmacSHA256(key: kRegion, message: service)
        return hmacSHA256(key: kService, message: "aws4_request")
    }

    public static func uriEncode(_ value: String, encodeSlash: Bool) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        if !encodeSlash { allowed.insert("/") }
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    public static func canonicalURI(bucket: String, key: String, pathStyle: Bool) -> String {
        if pathStyle {
            if key.isEmpty { return "/\(uriEncode(bucket, encodeSlash: true))" }
            return "/\(uriEncode(bucket, encodeSlash: true))/\(uriEncode(key, encodeSlash: false))"
        }
        if key.isEmpty { return "/" }
        return "/\(uriEncode(key, encodeSlash: false))"
    }

    public static func hostHeader(endpoint: URL, bucket: String, pathStyle: Bool) -> String {
        let host = endpoint.host ?? "localhost"
        let port = endpoint.port
        let hostPort: String
        if let port, port != 80, port != 443 {
            hostPort = "\(host):\(port)"
        } else {
            hostPort = host
        }
        if pathStyle { return hostPort }
        return "\(bucket).\(hostPort)"
    }

    public static func signedHeaders(
        method: String,
        configuration: S3Configuration,
        key: String,
        query: String = "",
        payload: Data,
        contentType: String?,
        now: Date = Date()
    ) -> [String: String] {
        let amzDate = iso8601Basic(now)
        let dateStamp = String(amzDate.prefix(8))
        let payloadHash = sha256Hex(payload)
        let host = hostHeader(endpoint: configuration.endpoint, bucket: configuration.bucket, pathStyle: configuration.pathStyle)
        var headers: [String: String] = [
            "host": host,
            "x-amz-content-sha256": payloadHash,
            "x-amz-date": amzDate
        ]
        if let contentType {
            headers["content-type"] = contentType
        }
        let signedHeaderNames = headers.keys.sorted()
        let canonicalHeaders = signedHeaderNames.map { "\($0):\(headers[$0]!.trimmingCharacters(in: .whitespaces))\n" }.joined()
        let signedHeaders = signedHeaderNames.joined(separator: ";")
        let canonical = [
            method,
            canonicalURI(bucket: configuration.bucket, key: key, pathStyle: configuration.pathStyle),
            query,
            canonicalHeaders,
            signedHeaders,
            payloadHash
        ].joined(separator: "\n")
        let scope = "\(dateStamp)/\(configuration.region)/s3/aws4_request"
        let stringToSign = [
            "AWS4-HMAC-SHA256",
            amzDate,
            scope,
            sha256Hex(Data(canonical.utf8))
        ].joined(separator: "\n")
        let signature = hmacSHA256(
            key: signingKey(secret: configuration.secretKey, dateStamp: dateStamp, region: configuration.region),
            message: stringToSign
        ).map { String(format: "%02x", $0) }.joined()
        headers["authorization"] = "AWS4-HMAC-SHA256 Credential=\(configuration.accessKey)/\(scope), SignedHeaders=\(signedHeaders), Signature=\(signature)"
        return headers
    }

    public static func iso8601Basic(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: date)
    }
}
