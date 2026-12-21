import Foundation

public struct ObjectIdentity: Equatable, Sendable {
    public var prefix: String
    public var siteName: String
    public var meterName: String
    public var deviceId: String

    public init(prefix: String, siteName: String, meterName: String, deviceId: String) {
        self.prefix = prefix
        self.siteName = siteName
        self.meterName = meterName
        self.deviceId = deviceId
    }
}

public struct ObjectKeys: Equatable, Sendable {
    public var imageKey: String
    public var sidecarKey: String
    public var catalogKey: String
    public var deviceIndexKey: String
    public var deviceMarkerKey: String
    public var fileStem: String

    public init(imageKey: String, sidecarKey: String, catalogKey: String, deviceIndexKey: String, deviceMarkerKey: String, fileStem: String) {
        self.imageKey = imageKey
        self.sidecarKey = sidecarKey
        self.catalogKey = catalogKey
        self.deviceIndexKey = deviceIndexKey
        self.deviceMarkerKey = deviceMarkerKey
        self.fileStem = fileStem
    }
}

public enum ObjectNaming {
    public static func sanitize(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let mapped = trimmed.map { character -> Character in
            if character.isLetter || character.isNumber || character == "-" || character == "_" {
                return character
            }
            return "-"
        }
        let collapsed = String(mapped)
            .replacingOccurrences(of: "--+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return collapsed.isEmpty ? "unnamed" : collapsed
    }

    public static func confidenceToken(_ confidence: Double) -> String {
        let clamped = min(1, max(0, confidence))
        let scaled = Int((clamped * 100).rounded())
        return String(format: "c%03d", scaled)
    }

    public static func timestampToken(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: date)
    }

    public static func keys(identity: ObjectIdentity, capturedAt: Date, confidence: Double, captureId: String) -> ObjectKeys {
        let prefix = sanitize(identity.prefix.isEmpty ? "polari" : identity.prefix)
        let site = sanitize(identity.siteName)
        let meter = sanitize(identity.meterName)
        let device = sanitize(identity.deviceId)
        let stamp = timestampToken(capturedAt)
        let conf = confidenceToken(confidence)
        let shortId = sanitize(captureId).replacingOccurrences(of: "-", with: "").prefix(8)
        let stem = "\(stamp)_\(site)_\(meter)_\(device)_\(shortId)_\(conf)"
        let calendar = Calendar(identifier: .gregorian)
        var utc = calendar
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let year = utc.component(.year, from: capturedAt)
        let month = String(format: "%02d", utc.component(.month, from: capturedAt))
        let day = String(format: "%02d", utc.component(.day, from: capturedAt))
        let captureRoot = "\(prefix)/captures/\(site)/\(meter)/\(device)/\(year)/\(month)/\(day)"
        return ObjectKeys(
            imageKey: "\(captureRoot)/\(stem).jpg",
            sidecarKey: "\(captureRoot)/\(stem).json",
            catalogKey: "\(prefix)/catalog/\(device)/\(stamp)_\(sanitize(captureId))_\(conf).json",
            deviceIndexKey: "\(prefix)/catalog/\(device)/index.json",
            deviceMarkerKey: "\(prefix)/catalog/devices/\(device).json",
            fileStem: stem
        )
    }
}

public struct RegionResult: Codable, Equatable, Sendable {
    public var id: String
    public var label: String
    public var meterName: String
    public var kind: RegionKind
    public var value: String
    public var confidence: Double

    public init(id: String, label: String, meterName: String, kind: RegionKind, value: String, confidence: Double) {
        self.id = id
        self.label = label
        self.meterName = meterName
        self.kind = kind
        self.value = value
        self.confidence = confidence
    }
}

public struct CaptureSidecar: Codable, Equatable, Sendable {
    public var captureId: String
    public var capturedAt: Date
    public var deviceId: String
    public var siteName: String
    public var meterName: String
    public var overallConfidence: Double
    public var confidenceToken: String
    public var regions: [RegionResult]
    public var imageKey: String
    public var sidecarKey: String
    public var catalogKey: String

    public init(
        captureId: String,
        capturedAt: Date,
        deviceId: String,
        siteName: String,
        meterName: String,
        overallConfidence: Double,
        confidenceToken: String,
        regions: [RegionResult],
        imageKey: String,
        sidecarKey: String,
        catalogKey: String
    ) {
        self.captureId = captureId
        self.capturedAt = capturedAt
        self.deviceId = deviceId
        self.siteName = siteName
        self.meterName = meterName
        self.overallConfidence = overallConfidence
        self.confidenceToken = confidenceToken
        self.regions = regions
        self.imageKey = imageKey
        self.sidecarKey = sidecarKey
        self.catalogKey = catalogKey
    }
}

public struct CatalogEntry: Codable, Equatable, Sendable, Identifiable {
    public var id: String { captureId }
    public var captureId: String
    public var capturedAt: Date
    public var deviceId: String
    public var siteName: String
    public var meterName: String
    public var overallConfidence: Double
    public var values: [RegionResult]
    public var imageKey: String
    public var sidecarKey: String

    public init(from sidecar: CaptureSidecar) {
        captureId = sidecar.captureId
        capturedAt = sidecar.capturedAt
        deviceId = sidecar.deviceId
        siteName = sidecar.siteName
        meterName = sidecar.meterName
        overallConfidence = sidecar.overallConfidence
        values = sidecar.regions
        imageKey = sidecar.imageKey
        sidecarKey = sidecar.sidecarKey
    }
}

public struct DeviceIndex: Codable, Equatable, Sendable {
    public var deviceId: String
    public var siteName: String
    public var meterName: String
    public var updatedAt: Date
    public var entries: [CatalogEntry]

    public init(deviceId: String, siteName: String, meterName: String, updatedAt: Date, entries: [CatalogEntry]) {
        self.deviceId = deviceId
        self.siteName = siteName
        self.meterName = meterName
        self.updatedAt = updatedAt
        self.entries = entries
    }
}

public enum JSONCoding {
    public static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    public static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
