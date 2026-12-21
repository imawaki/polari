import Combine
import CoreMotion
import Foundation
import PolariCore
import UIKit

enum AppScreen: Equatable {
    case missingConfiguration
    case setup
    case capture
    case moved
}

@MainActor
final class AppModel: ObservableObject {
    @Published var screen: AppScreen = .missingConfiguration
    @Published var config: ManagedAppConfig?
    @Published var setup: DeviceSetup?
    @Published var lastReadings: [RegionResult] = []
    @Published var lastCaptureAt: Date?
    @Published var pendingCount = 0
    @Published var lastUploadMessage = ""
    @Published var statusMessage = ""
    @Published var previewImage: UIImage?
    @Published var setupRegions: [CaptureRegion] = []

    let camera = CameraController()
    private let motion = CMMotionManager()
    private var store: CaptureStore?
    private var captureTimer: Timer?
    private var uploadTimer: Timer?
    private var started = false
    private let reader = VisionMeterReader()
    private let sevenSegment = RegionMeterReader()

    func start() {
        guard !started else { return }
        started = true
        reloadConfiguration()
        prepareStore()
        restoreSetup()
        camera.start()
        startMotion()
        refreshScreen()
        startTimers()
        Task { await refreshPreviewLoop() }
    }

    func reloadConfiguration() {
        if let managed = ManagedAppConfig.loadFromManagedDefaults() {
            config = managed
            return
        }
        if let json = ProcessInfo.processInfo.arguments.drop(while: { $0 != "-polariManagedConfigJSON" }).dropFirst().first,
           let data = json.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            config = ManagedAppConfig.parse(object)
            return
        }
        if ProcessInfo.processInfo.arguments.contains("-polariUseLocalMock") {
            config = ManagedAppConfig.parse([
                "s3Endpoint": "http://127.0.0.1:9000",
                "s3Region": "us-east-1",
                "s3Bucket": "meters",
                "s3AccessKey": "local",
                "s3SecretKey": "local",
                "s3UsePathStyle": true,
                "siteName": "Lab",
                "meterName": "Bench meter",
                "deviceId": "simulator-01",
                "captureIntervalSeconds": 15,
                "uploadIntervalSeconds": 20
            ])
            return
        }
        config = nil
    }

    func saveSetup(regions: [CaptureRegion]) {
        let gravity = currentGravity()
        let setup = DeviceSetup(regions: regions, gravity: gravity, completedAt: Date())
        try? store?.saveSetup(setup)
        if let image = currentGrayscale() {
            try? store?.saveReference(image)
        }
        self.setup = setup
        setupRegions = regions
        refreshScreen()
        Task { await captureOnce() }
    }

    func uploadNow() async {
        await uploadOnce()
    }

    func beginSetupAgain() {
        try? store?.clearSetup()
        setup = nil
        setupRegions = []
        screen = .setup
    }

    private func prepareStore() {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Polari", isDirectory: true)
        store = try? CaptureStore(directory: directory)
        pendingCount = (try? store?.pendingCaptures().count) ?? 0
    }

    private func restoreSetup() {
        setup = store?.loadSetup()
        setupRegions = setup?.regions ?? []
    }

    private func refreshScreen() {
        if config == nil {
            screen = .missingConfiguration
            return
        }
        guard let setup, setup.isComplete else {
            screen = .setup
            return
        }
        if poseMoved(from: setup) || sceneMoved() {
            screen = .moved
            return
        }
        screen = .capture
    }

    private func startTimers() {
        captureTimer?.invalidate()
        uploadTimer?.invalidate()
        let captureInterval = config?.captureIntervalSeconds ?? 60
        let uploadInterval = config?.uploadIntervalSeconds ?? 3600
        captureTimer = Timer.scheduledTimer(withTimeInterval: captureInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.captureOnce()
            }
        }
        uploadTimer = Timer.scheduledTimer(withTimeInterval: uploadInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.uploadOnce()
            }
        }
        Task { await captureOnce() }
    }

    private func captureOnce() async {
        refreshScreen()
        guard screen == .capture, let config, let setup, let store else { return }
        guard let jpeg = camera.latestJPEG() ?? simulatorJPEG(),
              let gray = camera.latestGrayscale() ?? simulatorGrayscale() else {
            statusMessage = String(localized: "status.camera_unavailable")
            return
        }
        previewImage = UIImage(data: jpeg)
        var results: [RegionResult] = []
        for region in setup.regions {
            let crop = gray.cropped(to: region.rect.pixelRect(imageWidth: gray.width, imageHeight: gray.height))
            let segment = sevenSegment.readSevenSegment(crop)
            let lcd = await reader.readLCD(jpeg: jpeg, region: region.rect)
            let chosen = sevenSegment.choose(kind: region.kind, sevenSegment: segment, lcd: lcd)
            results.append(
                RegionResult(
                    id: region.id.uuidString,
                    label: region.label,
                    meterName: region.meterName.isEmpty ? config.meterName : region.meterName,
                    kind: region.kind,
                    value: chosen.text,
                    confidence: chosen.confidence
                )
            )
        }
        lastReadings = results
        lastCaptureAt = Date()
        let confidence = OverallConfidence.average(of: results)
        let captureId = UUID().uuidString
        let keys = ObjectNaming.keys(identity: config.identity, capturedAt: lastCaptureAt ?? Date(), confidence: confidence, captureId: captureId)
        let sidecar = CaptureSidecar(
            captureId: captureId,
            capturedAt: lastCaptureAt ?? Date(),
            deviceId: config.deviceId,
            siteName: config.siteName,
            meterName: config.meterName,
            overallConfidence: confidence,
            confidenceToken: ObjectNaming.confidenceToken(confidence),
            regions: results,
            imageKey: keys.imageKey,
            sidecarKey: keys.sidecarKey,
            catalogKey: keys.catalogKey
        )
        _ = try? store.enqueue(imageJPEG: jpeg, sidecar: sidecar)
        pendingCount = (try? store.pendingCaptures().count) ?? 0
        statusMessage = String(localized: "status.captured")
    }

    private func uploadOnce() async {
        guard let config, let store else { return }
        let client = S3Client(configuration: config.s3Configuration)
        let index = try? store.deviceIndex()
        let marker = try? JSONCoding.encoder.encode([
            "deviceId": config.deviceId,
            "siteName": config.siteName,
            "meterName": config.meterName
        ])
        let result = await UploadCoordinator().uploadPending(
            store: store,
            uploader: client,
            index: index,
            deviceMarker: marker
        )
        pendingCount = result.remaining
        if result.failed > 0 {
            lastUploadMessage = String(localized: "status.upload_kept")
        } else if result.uploaded > 0 {
            lastUploadMessage = String(localized: "status.upload_ok")
        } else {
            lastUploadMessage = String(localized: "status.upload_idle")
        }
    }

    private func refreshPreviewLoop() async {
        while !Task.isCancelled {
            if let image = camera.latestPreviewImage() ?? simulatorPreview() {
                previewImage = image
            }
            try? await Task.sleep(nanoseconds: 400_000_000)
        }
    }

    private func startMotion() {
        guard motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 0.5
        motion.startDeviceMotionUpdates()
    }

    private func currentGravity() -> GravitySample {
        if let gravity = motion.deviceMotion?.gravity {
            return GravitySample(x: gravity.x, y: gravity.y, z: gravity.z)
        }
        return GravitySample(x: 0, y: -1, z: 0)
    }

    private func poseMoved(from setup: DeviceSetup) -> Bool {
        MoveDetector.poseChanged(setup: setup.gravity, current: currentGravity())
    }

    private func sceneMoved() -> Bool {
        guard let reference = store?.loadReference(), let current = currentGrayscale() else { return false }
        return SceneChange.hasChanged(reference: reference, current: current)
    }

    private func currentGrayscale() -> GrayscaleImage? {
        camera.latestGrayscale() ?? simulatorGrayscale()
    }

    private func simulatorPreview() -> UIImage? {
        guard camera.usesSimulatorFallback else { return nil }
        return UIImage(data: simulatorJPEG() ?? Data())
    }

    private func simulatorJPEG() -> Data? {
        guard camera.usesSimulatorFallback else { return nil }
        return ImageCodec.jpegData(from: SimulatorMeterScene.image())
    }

    private func simulatorGrayscale() -> GrayscaleImage? {
        guard camera.usesSimulatorFallback else { return nil }
        return ImageCodec.grayscale(from: SimulatorMeterScene.image())
    }
}

enum SimulatorMeterScene {
    static func image() -> GrayscaleImage {
        var canvas = GrayscaleImage(width: 640, height: 360, fill: 30)
        blit(SevenSegmentRenderer.render("128.4", ink: 230, background: 18), onto: &canvas, x: 40, y: 80)
        blit(SevenSegmentRenderer.render("56.0", ink: 20, background: 230), onto: &canvas, x: 340, y: 90)
        return canvas
    }

    private static func blit(_ glyph: GrayscaleImage, onto canvas: inout GrayscaleImage, x: Int, y: Int) {
        for yy in 0..<glyph.height {
            for xx in 0..<glyph.width {
                let dx = x + xx
                let dy = y + yy
                if dx < canvas.width && dy < canvas.height {
                    canvas[dx, dy] = glyph[xx, yy]
                }
            }
        }
    }
}
