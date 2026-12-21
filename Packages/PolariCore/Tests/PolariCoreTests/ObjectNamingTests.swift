import XCTest
@testable import PolariCore

final class ObjectNamingTests: XCTestCase {
    func testFilenameContainsSiteMeterDeviceAndConfidence() {
        let identity = ObjectIdentity(prefix: "polari", siteName: "Tokyo Plant", meterName: "Line/1", deviceId: "iPhone 03")
        let date = ISO8601DateFormatter().date(from: "2026-12-22T01:30:15Z")!
        let keys = ObjectNaming.keys(identity: identity, capturedAt: date, confidence: 0.87, captureId: "abc-123")

        XCTAssertTrue(keys.imageKey.contains("Tokyo-Plant"))
        XCTAssertTrue(keys.imageKey.contains("Line-1"))
        XCTAssertTrue(keys.imageKey.contains("iPhone-03"))
        XCTAssertTrue(keys.imageKey.hasSuffix("_abc123_c087.jpg"))
        XCTAssertTrue(keys.sidecarKey.hasSuffix("_abc123_c087.json"))
        XCTAssertTrue(keys.imageKey.contains("2026/12/22"))
        XCTAssertEqual(keys.deviceIndexKey, "polari/catalog/iPhone-03/index.json")
        XCTAssertEqual(ObjectNaming.confidenceToken(0.9), "c090")
        XCTAssertEqual(ObjectNaming.sanitize("  "), "unnamed")
    }

    func testSidecarCarriesConfidenceAndIdentity() throws {
        let sidecar = CaptureSidecar(
            captureId: "cap-1",
            capturedAt: Date(timeIntervalSince1970: 1_798_000_000),
            deviceId: "phone-a",
            siteName: "site-a",
            meterName: "meter-a",
            overallConfidence: 0.91,
            confidenceToken: "c091",
            regions: [
                RegionResult(id: "r1", label: "kWh", meterName: "meter-a", kind: .lcd, value: "123.4", confidence: 0.91)
            ],
            imageKey: "img.jpg",
            sidecarKey: "img.json",
            catalogKey: "cat.json"
        )
        let data = try JSONCoding.encoder.encode(sidecar)
        let decoded = try JSONCoding.decoder.decode(CaptureSidecar.self, from: data)
        XCTAssertEqual(decoded.deviceId, "phone-a")
        XCTAssertEqual(decoded.siteName, "site-a")
        XCTAssertEqual(decoded.meterName, "meter-a")
        XCTAssertEqual(decoded.confidenceToken, "c091")
        XCTAssertEqual(decoded.regions.first?.value, "123.4")
    }

    func testManagedConfigParsesMDMDictionary() {
        let parsed = ManagedAppConfig.parse([
            "s3Endpoint": "https://s3.example.test",
            "s3Region": "ap-northeast-1",
            "s3Bucket": "meters",
            "s3AccessKey": "AKIA",
            "s3SecretKey": "secret",
            "s3UsePathStyle": "true",
            "siteName": "北棟",
            "meterName": "電力量計",
            "deviceId": "phone-9",
            "captureIntervalSeconds": "60",
            "uploadIntervalSeconds": 3600
        ])
        XCTAssertEqual(parsed?.siteName, "北棟")
        XCTAssertEqual(parsed?.captureIntervalSeconds, 60)
        XCTAssertEqual(parsed?.uploadIntervalSeconds, 3600)
        XCTAssertEqual(parsed?.s3UsePathStyle, true)
        XCTAssertNil(ManagedAppConfig.parse(["s3Bucket": "only-bucket"]))
    }
}
