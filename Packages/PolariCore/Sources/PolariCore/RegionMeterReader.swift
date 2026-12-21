import Foundation

public struct RegionMeterReader: Sendable {
    private let sevenSegment = SevenSegmentReader()

    public init() {}

    public func readSevenSegment(_ image: GrayscaleImage) -> DigitRead {
        sevenSegment.read(image)
    }

    public func choose(kind: RegionKind, sevenSegment segment: DigitRead, lcd: DigitRead) -> DigitRead {
        switch kind {
        case .sevenSegment:
            return segment.text.isEmpty ? lcd : segment
        case .lcd:
            return lcd.text.isEmpty ? segment : lcd
        case .auto:
            if segment.confidence >= 0.72 && !segment.text.isEmpty {
                return segment
            }
            if lcd.confidence >= segment.confidence && !lcd.text.isEmpty {
                return lcd
            }
            return segment.text.isEmpty ? lcd : segment
        }
    }
}
