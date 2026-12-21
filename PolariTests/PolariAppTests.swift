import XCTest
import PolariCore

final class PolariAppTests: XCTestCase {
    func testFilenameAndRetryHelpersAreAvailableToTheAppTarget() {
        XCTAssertEqual(ObjectNaming.confidenceToken(0.5), "c050")
        XCTAssertTrue(RetryPolicy.shouldKeepOnDevice(uploadSucceeded: false))
        let image = SevenSegmentRenderer.render("42")
        XCTAssertEqual(SevenSegmentReader().read(image).text, "42")
    }
}
