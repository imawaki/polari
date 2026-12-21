import XCTest
@testable import PolariCore

final class SevenSegmentReaderTests: XCTestCase {
    let reader = SevenSegmentReader()

    func testReadsSingleDigits() {
        for digit in ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"] {
            let image = SevenSegmentRenderer.render(digit)
            let result = reader.read(image)
            XCTAssertEqual(result.text, digit, "digit \(digit) read as \(result.text)")
            XCTAssertGreaterThan(result.confidence, 0.6)
        }
    }

    func testReadsMultiDigitValue() {
        let image = SevenSegmentRenderer.render("1234")
        let result = reader.read(image)
        XCTAssertEqual(result.text, "1234")
        XCTAssertGreaterThan(result.confidence, 0.6)
    }

    func testReadsDecimalValue() {
        let image = SevenSegmentRenderer.render("12.5")
        let result = reader.read(image)
        XCTAssertEqual(result.text, "12.5")
    }

    func testReadsLightOnDarkDisplay() {
        let image = SevenSegmentRenderer.render("908", ink: 240, background: 18)
        let result = reader.read(image)
        XCTAssertEqual(result.text, "908")
    }

    func testDigitTextParserKeepsDecimalsAndMultipleValues() {
        XCTAssertEqual(DigitTextParser.primaryValue(in: "  12.34 kWh "), "12.34")
        XCTAssertEqual(DigitTextParser.numericTokens(in: "A 10.5  B 20"), ["10.5", "20"])
        XCTAssertEqual(DigitTextParser.allValues(in: "V 100.2 A 3.1"), "100.2 3.1")
        XCTAssertEqual(DigitTextParser.primaryValue(in: "O8.1"), "08.1")
    }

    func testAutoReaderPrefersConfidentSevenSegment() {
        let chooser = RegionMeterReader()
        let chosen = chooser.choose(
            kind: .auto,
            sevenSegment: DigitRead(text: "42", confidence: 0.9),
            lcd: DigitRead(text: "41", confidence: 0.8)
        )
        XCTAssertEqual(chosen.text, "42")
    }

    func testSceneChangeDetectsMovedFrame() {
        let a = SevenSegmentRenderer.render("111")
        let b = SevenSegmentRenderer.render("888")
        XCTAssertFalse(SceneChange.hasChanged(reference: a, current: a, threshold: 0.18))
        XCTAssertTrue(SceneChange.hasChanged(reference: a, current: b, threshold: 0.05))
    }
}
