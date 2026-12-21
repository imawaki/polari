import XCTest
@testable import PolariCore

final class UploadRetryTests: XCTestCase {
    func testFailedUploadStaysOnDeviceUntilSuccess() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = try CaptureStore(directory: directory)
        let sidecar = sampleSidecar()
        _ = try store.enqueue(imageJPEG: Data("jpeg-bytes".utf8), sidecar: sidecar)

        let failing = RecordingUploader(failUntilAttempt: 10)
        let coordinator = UploadCoordinator()
        let first = await coordinator.uploadPending(store: store, uploader: failing, index: nil, deviceMarker: nil)
        XCTAssertEqual(first.uploaded, 0)
        XCTAssertEqual(first.failed, 1)
        XCTAssertEqual(first.remaining, 1)
        XCTAssertEqual(try store.pendingCaptures().count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.imageURL(for: try store.pendingCaptures()[0]).path))
        XCTAssertEqual(try store.pendingCaptures()[0].attempts, 1)

        let succeeding = RecordingUploader(failUntilAttempt: 0)
        let second = await coordinator.uploadPending(store: store, uploader: succeeding, index: nil, deviceMarker: nil)
        XCTAssertEqual(second.uploaded, 1)
        XCTAssertEqual(second.remaining, 0)
        XCTAssertTrue(try store.pendingCaptures().isEmpty)
        XCTAssertEqual(succeeding.keys, [sidecar.imageKey, sidecar.sidecarKey, sidecar.catalogKey])
        XCTAssertTrue(RetryPolicy.shouldKeepOnDevice(uploadSucceeded: false))
        XCTAssertFalse(RetryPolicy.shouldKeepOnDevice(uploadSucceeded: true))
        XCTAssertEqual(RetryPolicy.nextDelaySeconds(attempts: 0), 5)
        XCTAssertEqual(RetryPolicy.nextDelaySeconds(attempts: 3), 40)
    }

    func testPartialFailureKeepsOnlyFailedItem() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = try CaptureStore(directory: directory)
        let first = sampleSidecar(id: "one", imageKey: "img-one.jpg", sidecarKey: "img-one.json", catalogKey: "cat-one.json")
        let second = sampleSidecar(id: "two", imageKey: "img-two.jpg", sidecarKey: "img-two.json", catalogKey: "cat-two.json")
        _ = try store.enqueue(imageJPEG: Data("a".utf8), sidecar: first)
        _ = try store.enqueue(imageJPEG: Data("b".utf8), sidecar: second)

        let uploader = SelectiveUploader(failingKeys: ["img-two.jpg"])
        let result = await UploadCoordinator().uploadPending(store: store, uploader: uploader, index: nil, deviceMarker: nil)
        XCTAssertEqual(result.uploaded, 1)
        XCTAssertEqual(result.failed, 1)
        XCTAssertEqual(try store.pendingCaptures().map(\.id), ["two"])
    }

    private func sampleSidecar(
        id: String = "cap-1",
        imageKey: String = "polari/captures/site/meter/phone/2026/12/22/stamp_c090.jpg",
        sidecarKey: String = "polari/captures/site/meter/phone/2026/12/22/stamp_c090.json",
        catalogKey: String = "polari/catalog/phone/stamp_cap-1_c090.json"
    ) -> CaptureSidecar {
        CaptureSidecar(
            captureId: id,
            capturedAt: Date(timeIntervalSince1970: 1_798_000_000),
            deviceId: "phone",
            siteName: "site",
            meterName: "meter",
            overallConfidence: 0.9,
            confidenceToken: "c090",
            regions: [RegionResult(id: "r", label: "main", meterName: "meter", kind: .sevenSegment, value: "12", confidence: 0.9)],
            imageKey: imageKey,
            sidecarKey: sidecarKey,
            catalogKey: catalogKey
        )
    }
}

final class RecordingUploader: ObjectUploader, @unchecked Sendable {
    private var attempt = 0
    private let failUntilAttempt: Int
    private(set) var keys: [String] = []

    init(failUntilAttempt: Int) {
        self.failUntilAttempt = failUntilAttempt
    }

    func put(key: String, data: Data, contentType: String) async throws {
        attempt += 1
        if attempt <= failUntilAttempt {
            throw S3ClientError.httpStatus(503, "unavailable")
        }
        keys.append(key)
    }
}

final class SelectiveUploader: ObjectUploader, @unchecked Sendable {
    let failingKeys: Set<String>
    init(failingKeys: Set<String>) { self.failingKeys = failingKeys }

    func put(key: String, data: Data, contentType: String) async throws {
        if failingKeys.contains(key) {
            throw S3ClientError.httpStatus(500, "fail")
        }
    }
}
