import Foundation

public struct ManagedAppConfig: Equatable, Sendable {
    public var s3Endpoint: URL
    public var s3Region: String
    public var s3Bucket: String
    public var s3AccessKey: String
    public var s3SecretKey: String
    public var s3Prefix: String
    public var s3UsePathStyle: Bool
    public var siteName: String
    public var meterName: String
    public var deviceId: String
    public var captureIntervalSeconds: TimeInterval
    public var uploadIntervalSeconds: TimeInterval

    public init(
        s3Endpoint: URL,
        s3Region: String,
        s3Bucket: String,
        s3AccessKey: String,
        s3SecretKey: String,
        s3Prefix: String = "polari",
        s3UsePathStyle: Bool = true,
        siteName: String,
        meterName: String,
        deviceId: String,
        captureIntervalSeconds: TimeInterval = 60,
        uploadIntervalSeconds: TimeInterval = 3600
    ) {
        self.s3Endpoint = s3Endpoint
        self.s3Region = s3Region
        self.s3Bucket = s3Bucket
        self.s3AccessKey = s3AccessKey
        self.s3SecretKey = s3SecretKey
        self.s3Prefix = s3Prefix
        self.s3UsePathStyle = s3UsePathStyle
        self.siteName = siteName
        self.meterName = meterName
        self.deviceId = deviceId
        self.captureIntervalSeconds = captureIntervalSeconds
        self.uploadIntervalSeconds = uploadIntervalSeconds
    }

    public var identity: ObjectIdentity {
        ObjectIdentity(prefix: s3Prefix, siteName: siteName, meterName: meterName, deviceId: deviceId)
    }

    public var s3Configuration: S3Configuration {
        S3Configuration(
            endpoint: s3Endpoint,
            region: s3Region,
            bucket: s3Bucket,
            accessKey: s3AccessKey,
            secretKey: s3SecretKey,
            pathStyle: s3UsePathStyle
        )
    }

    public static let managedDefaultsKey = "com.apple.configuration.managed"

    public static func parse(_ dictionary: [String: Any]?) -> ManagedAppConfig? {
        guard let dictionary else { return nil }
        guard
            let endpointString = string(dictionary["s3Endpoint"]),
            let endpoint = URL(string: endpointString),
            let bucket = string(dictionary["s3Bucket"]),
            let access = string(dictionary["s3AccessKey"]),
            let secret = string(dictionary["s3SecretKey"]),
            let site = string(dictionary["siteName"]),
            let meter = string(dictionary["meterName"]),
            let device = string(dictionary["deviceId"])
        else {
            return nil
        }
        let region = string(dictionary["s3Region"]) ?? "us-east-1"
        let prefix = string(dictionary["s3Prefix"]) ?? "polari"
        let pathStyle = bool(dictionary["s3UsePathStyle"]) ?? true
        let capture = max(5, time(dictionary["captureIntervalSeconds"]) ?? 60)
        let upload = max(5, time(dictionary["uploadIntervalSeconds"]) ?? 3600)
        return ManagedAppConfig(
            s3Endpoint: endpoint,
            s3Region: region,
            s3Bucket: bucket,
            s3AccessKey: access,
            s3SecretKey: secret,
            s3Prefix: prefix,
            s3UsePathStyle: pathStyle,
            siteName: site,
            meterName: meter,
            deviceId: device,
            captureIntervalSeconds: capture,
            uploadIntervalSeconds: upload
        )
    }

    public static func loadFromManagedDefaults(_ defaults: UserDefaults = .standard) -> ManagedAppConfig? {
        parse(defaults.dictionary(forKey: managedDefaultsKey))
    }

    private static func string(_ value: Any?) -> String? {
        if let string = value as? String {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let number = value as? NSNumber {
            return number.stringValue
        }
        return nil
    }

    private static func bool(_ value: Any?) -> Bool? {
        if let bool = value as? Bool { return bool }
        if let number = value as? NSNumber { return number.boolValue }
        if let string = value as? String {
            switch string.lowercased() {
            case "true", "yes", "1": return true
            case "false", "no", "0": return false
            default: return nil
            }
        }
        return nil
    }

    private static func time(_ value: Any?) -> TimeInterval? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return TimeInterval(string) }
        return nil
    }
}

public struct CaptureRegion: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var label: String
    public var meterName: String
    public var kind: RegionKind
    public var rect: NormalizedRect

    public init(id: UUID = UUID(), label: String, meterName: String, kind: RegionKind, rect: NormalizedRect) {
        self.id = id
        self.label = label
        self.meterName = meterName
        self.kind = kind
        self.rect = rect
    }
}

public struct DeviceSetup: Codable, Equatable, Sendable {
    public var regions: [CaptureRegion]
    public var gravity: GravitySample
    public var completedAt: Date

    public init(regions: [CaptureRegion], gravity: GravitySample, completedAt: Date) {
        self.regions = regions
        self.gravity = gravity
        self.completedAt = completedAt
    }

    public var isComplete: Bool {
        !regions.isEmpty && regions.allSatisfy { $0.rect.isValid }
    }
}

public enum OverallConfidence {
    public static func average(of regions: [RegionResult]) -> Double {
        guard !regions.isEmpty else { return 0 }
        return regions.map(\.confidence).reduce(0, +) / Double(regions.count)
    }
}
