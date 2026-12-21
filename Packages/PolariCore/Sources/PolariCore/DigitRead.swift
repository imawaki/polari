import Foundation

public enum RegionKind: String, Codable, Sendable, CaseIterable {
    case sevenSegment
    case lcd
    case auto
}

public struct DigitRead: Equatable, Sendable {
    public var text: String
    public var confidence: Double

    public init(text: String, confidence: Double) {
        self.text = text
        self.confidence = min(1, max(0, confidence))
    }

    public static let empty = DigitRead(text: "", confidence: 0)
}

public enum DigitTextParser {
    /// Pulls meter-like numeric tokens from OCR text, keeping decimal points.
    public static func numericTokens(in text: String) -> [String] {
        let normalized = text
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "O", with: "0")
            .replacingOccurrences(of: "o", with: "0")
            .replacingOccurrences(of: "l", with: "1")
            .replacingOccurrences(of: "I", with: "1")
        var tokens: [String] = []
        var current = ""
        var seenDigit = false
        var seenDot = false

        func flush() {
            if seenDigit {
                var token = current
                if token.hasPrefix(".") { token = "0" + token }
                if token.hasSuffix(".") { token.removeLast() }
                if token == "-" { token = "" }
                if !token.isEmpty && token != "-" {
                    tokens.append(token)
                }
            }
            current = ""
            seenDigit = false
            seenDot = false
        }

        for character in normalized {
            if character == "-" && current.isEmpty {
                current.append(character)
            } else if character.isNumber {
                current.append(character)
                seenDigit = true
            } else if character == "." && seenDigit && !seenDot {
                current.append(character)
                seenDot = true
            } else if character.isWhitespace || character == ":" || character == "/" {
                flush()
            } else {
                flush()
            }
        }
        flush()
        return tokens
    }

    public static func primaryValue(in text: String) -> String {
        numericTokens(in: text).first ?? ""
    }

    public static func allValues(in text: String) -> String {
        numericTokens(in: text).joined(separator: " ")
    }
}

public enum SceneChange {
    public static let defaultThreshold = 0.18

    public static func hasChanged(reference: GrayscaleImage, current: GrayscaleImage, threshold: Double = defaultThreshold) -> Bool {
        reference.meanAbsoluteDifference(from: current) >= threshold
    }
}

public struct GravitySample: Equatable, Sendable, Codable {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public func distance(to other: GravitySample) -> Double {
        let dx = x - other.x
        let dy = y - other.y
        let dz = z - other.z
        return (dx * dx + dy * dy + dz * dz).squareRoot()
    }
}

public enum MoveDetector {
    public static let gravityThreshold = 0.45

    public static func poseChanged(setup: GravitySample, current: GravitySample, threshold: Double = gravityThreshold) -> Bool {
        setup.distance(to: current) >= threshold
    }
}
